// SPDX-License-Identifier: GPL-2.0-only
/*
 * Planet Astro Slide 5G: left USB-C port (FUSB301A CC logic) as USB host.
 *
 * One SSUSB controller serves both USB-C ports. GPIO13 ("usb_sw") and
 * GPIO127 ("hdmi_usb_sw") route USB 2 data to the left port (high) or the
 * right port (low). The right port has the MT6360 TCPC; the left port only
 * this FUSB301A on i2c6 (0x25).
 *
 * Stock (vendor 4.14, drivers/input/aeonusb/aeonusb.c, uswitch/uswitch.c,
 * misc/mediatek/typec/fusb302/usb_typec.c):
 * - InitializeFUSB300(): FUSB301A mode 0x10 (DRP).
 * - A device on the left (aeonusb, EINT GPIO94 low): GPIO99
 *   ("wireless_chg_en"), GPIO126 ("sil9022_hdmi_pwren") and GPIO18
 *   ("lt8912_pwren") high, wait, read HDMI HPD (GPIO98); not HDMI ->
 *   GPIO13 + GPIO127 high and the controller to host
 *   (tcpc_otg_enable() = mt_usbhost_connect(); no MT6360 boost on this
 *   path). Unplug: those pins low, host off, data back right.
 * - A charger on the left (uswitch, EINT GPIO17 low): GPIO34
 *   ("usbl_chg_en", active low) low; normal boot sets it high
 *   (usb_gpio_init()).
 *
 * Measured 2026-12-16 with the FUSB301A's VBUSOK (nothing plugged in):
 * GPIO34 low connects the left VBUS to the internal VBUS rail (the right
 * port's 5 V appeared on the left; LK leaves it low); with GPIO34 high,
 * GPIO126 alone switches 5 V onto the left VBUS, GPIO99 and GPIO18 (HDMI
 * bridge power) do not.
 *
 * This driver: FUSB301A in DRP, polled (plus the optional IRQ);
 * charge-gpios (GPIO34) off unless a source (charger) is attached on the
 * left and the port is not the host; a sink on the left (a USB device) ->
 * vbus-gpios (GPIO126) on, role host, then data left; detach -> data
 * right, the right port's role, VBUS off. HDMI adapters are not told apart.
 *
 * Both ports share the SSUSB role, so this driver is the board's USB role
 * arbiter (2026-12-17): it registers a role switch for the right port's
 * TCPM (the MT6360 connector's graph points here) and forwards to SSUSB
 * (usb-role-switch). A device on the left takes the controller and the data
 * lines; the right port's last requested role is applied when it leaves.
 */

#include <linux/delay.h>
#include <linux/gpio/consumer.h>
#include <linux/i2c.h>
#include <linux/interrupt.h>
#include <linux/module.h>
#include <linux/mutex.h>
#include <linux/of.h>
#include <linux/usb/role.h>
#include <linux/workqueue.h>

#define FUSB_DEVICE_ID		0x01
#define FUSB_MODE		0x02
#define  FUSB_MODE_DRP		0x10
#define FUSB_RESET		0x05
#define  FUSB_RESET_SW		BIT(0)
#define FUSB_STATUS		0x11
#define  FUSB_STATUS_ATTACH	BIT(0)
#define FUSB_TYPE		0x12
#define  FUSB_TYPE_SOURCE	BIT(3)
#define  FUSB_TYPE_SINK		BIT(4)
#define FUSB_INTERRUPT		0x13

#define FUSB_POLL_MS		1000
#define FUSB_DEBOUNCE_MS	64
/* Host role up before the data lines are switched to the left port. */
#define FUSB_HOST_SETTLE_MS	200

struct astro_fusb {
	struct device *dev;
	struct i2c_client *client;
	struct mutex lock;
	struct delayed_work poll;
	struct gpio_descs *mux;		/* GPIO13, GPIO127: high = left port */
	struct gpio_descs *vbus;	/* GPIO126: left 5 V on */
	struct gpio_desc *charge;	/* GPIO34 (active low): left VBUS to the charger */
	struct usb_role_switch *role_sw;	/* SSUSB */
	struct usb_role_switch *arb_sw;		/* ours, for the right port */
	enum usb_role right_role;		/* last role TCPM asked for */
	bool left_host;
	bool source_seen;
};

static int astro_fusb_read(struct astro_fusb *fusb, u8 reg)
{
	return i2c_smbus_read_byte_data(fusb->client, reg);
}

static void astro_fusb_set_all(struct gpio_descs *descs, int value)
{
	unsigned int i;

	if (!descs)
		return;
	for (i = 0; i < descs->ndescs; i++)
		gpiod_set_value_cansleep(descs->desc[i], value);
}

/* Lock held. Looked up late: SSUSB may probe after us. */
static struct usb_role_switch *astro_fusb_role_sw(struct astro_fusb *fusb)
{
	struct usb_role_switch *sw;

	if (fusb->role_sw)
		return fusb->role_sw;
	sw = usb_role_switch_get(fusb->dev);
	if (IS_ERR_OR_NULL(sw)) {
		dev_warn(fusb->dev, "SSUSB role switch not ready: %ld\n",
			 PTR_ERR(sw));
		return NULL;
	}
	fusb->role_sw = sw;
	return sw;
}

/* Lock held. */
static void astro_fusb_left_attach(struct astro_fusb *fusb)
{
	struct usb_role_switch *sw = astro_fusb_role_sw(fusb);

	if (!sw)
		return;
	fusb->left_host = true;
	/*
	 * Power, host role, then data: mtu3 changes role from a work item;
	 * the wait lets the host port come up before the lines are connected.
	 */
	gpiod_set_value_cansleep(fusb->charge, 0);
	astro_fusb_set_all(fusb->vbus, 1);
	usb_role_switch_set_role(sw, USB_ROLE_HOST);
	msleep(FUSB_HOST_SETTLE_MS);
	astro_fusb_set_all(fusb->mux, 1);
	dev_info(fusb->dev, "left port: device attached, host\n");
}

/* Lock held. */
static void astro_fusb_left_detach(struct astro_fusb *fusb)
{
	fusb->left_host = false;
	astro_fusb_set_all(fusb->mux, 0);
	usb_role_switch_set_role(fusb->role_sw, fusb->right_role);
	astro_fusb_set_all(fusb->vbus, 0);
	dev_info(fusb->dev, "left port: detached, role %s\n",
		 usb_role_string(fusb->right_role));
}

/* Right port (TCPM) role request: applied unless the left port is host. */
static int astro_fusb_arb_set(struct usb_role_switch *arb, enum usb_role role)
{
	struct astro_fusb *fusb = usb_role_switch_get_drvdata(arb);
	struct usb_role_switch *sw;
	int ret = 0;

	mutex_lock(&fusb->lock);
	fusb->right_role = role;
	sw = astro_fusb_role_sw(fusb);
	if (!sw)
		ret = -EPROBE_DEFER;
	else if (!fusb->left_host)
		ret = usb_role_switch_set_role(sw, role);
	mutex_unlock(&fusb->lock);
	dev_dbg(fusb->dev, "right port: role %s%s\n", usb_role_string(role),
		fusb->left_host ? " (left port is host, deferred)" : "");
	return ret;
}

static enum usb_role astro_fusb_arb_get(struct usb_role_switch *arb)
{
	struct astro_fusb *fusb = usb_role_switch_get_drvdata(arb);
	enum usb_role role;

	mutex_lock(&fusb->lock);
	role = fusb->left_host ? USB_ROLE_HOST : fusb->right_role;
	mutex_unlock(&fusb->lock);
	return role;
}

static void astro_fusb_update(struct astro_fusb *fusb)
{
	int status, type;
	bool attached, sink, source;

	mutex_lock(&fusb->lock);
	/* Reading clears the interrupt flags; the result is not needed. */
	astro_fusb_read(fusb, FUSB_INTERRUPT);
	status = astro_fusb_read(fusb, FUSB_STATUS);
	type = astro_fusb_read(fusb, FUSB_TYPE);
	if (status < 0 || type < 0) {
		dev_warn_ratelimited(fusb->dev, "read failed: %d %d\n",
				     status, type);
		goto out;
	}

	attached = status & FUSB_STATUS_ATTACH;
	sink = attached && (type & FUSB_TYPE_SINK);
	source = attached && (type & FUSB_TYPE_SOURCE) && !sink;

	if (source != fusb->source_seen) {
		fusb->source_seen = source;
		dev_info(fusb->dev, "left port: source %s (status 0x%02x type 0x%02x)\n",
			 source ? "attached, charging path on" : "gone", status, type);
		/* Never while we drive the left VBUS ourselves. */
		gpiod_set_value_cansleep(fusb->charge, source && !fusb->left_host);
	}

	if (sink && !fusb->left_host)
		astro_fusb_left_attach(fusb);
	else if (!sink && fusb->left_host)
		astro_fusb_left_detach(fusb);
out:
	mutex_unlock(&fusb->lock);
}

static irqreturn_t astro_fusb_irq(int irq, void *data)
{
	struct astro_fusb *fusb = data;

	msleep(FUSB_DEBOUNCE_MS);
	astro_fusb_update(fusb);
	return IRQ_HANDLED;
}

static void astro_fusb_poll(struct work_struct *work)
{
	struct astro_fusb *fusb = container_of(to_delayed_work(work),
					       struct astro_fusb, poll);

	astro_fusb_update(fusb);
	queue_delayed_work(system_freezable_wq, &fusb->poll,
			   msecs_to_jiffies(FUSB_POLL_MS));
}

/* Soft reset, then DRP as stock. A reset also makes the chip re-detect a
 * device that was plugged in before boot. */
static int astro_fusb_init_chip(struct astro_fusb *fusb)
{
	int id, ret;

	id = astro_fusb_read(fusb, FUSB_DEVICE_ID);
	if (id < 0)
		return id;
	ret = i2c_smbus_write_byte_data(fusb->client, FUSB_RESET,
					FUSB_RESET_SW);
	if (ret)
		return ret;
	usleep_range(10000, 11000);
	ret = i2c_smbus_write_byte_data(fusb->client, FUSB_MODE,
					FUSB_MODE_DRP);
	if (ret)
		return ret;
	dev_info(fusb->dev, "FUSB301A id 0x%02x, DRP\n", id);
	return 0;
}

static int astro_fusb_probe(struct i2c_client *client)
{
	struct device *dev = &client->dev;
	struct usb_role_switch_desc arb_desc = { };
	struct astro_fusb *fusb;
	int ret;

	fusb = devm_kzalloc(dev, sizeof(*fusb), GFP_KERNEL);
	if (!fusb)
		return -ENOMEM;
	fusb->dev = dev;
	fusb->client = client;
	mutex_init(&fusb->lock);
	INIT_DELAYED_WORK(&fusb->poll, astro_fusb_poll);
	i2c_set_clientdata(client, fusb);

	fusb->mux = devm_gpiod_get_array(dev, "mux", GPIOD_OUT_LOW);
	if (IS_ERR(fusb->mux))
		return dev_err_probe(dev, PTR_ERR(fusb->mux), "mux gpios\n");
	fusb->vbus = devm_gpiod_get_array_optional(dev, "vbus", GPIOD_OUT_LOW);
	if (IS_ERR(fusb->vbus))
		return dev_err_probe(dev, PTR_ERR(fusb->vbus), "vbus gpios\n");
	/* Off (high) as stock's normal boot until a charger shows up. */
	fusb->charge = devm_gpiod_get_optional(dev, "charge", GPIOD_OUT_LOW);
	if (IS_ERR(fusb->charge))
		return dev_err_probe(dev, PTR_ERR(fusb->charge), "charge gpio\n");

	/*
	 * The right port's role path must not depend on the left port's chip:
	 * register the arbiter first; without the chip only the poll is off.
	 */
	arb_desc.fwnode = dev_fwnode(dev);
	arb_desc.set = astro_fusb_arb_set;
	arb_desc.get = astro_fusb_arb_get;
	arb_desc.driver_data = fusb;
	fusb->arb_sw = usb_role_switch_register(dev, &arb_desc);
	if (IS_ERR(fusb->arb_sw))
		return dev_err_probe(dev, PTR_ERR(fusb->arb_sw), "role switch\n");

	ret = astro_fusb_init_chip(fusb);
	if (ret) {
		dev_err(dev, "FUSB301A init failed (%d): left port off\n", ret);
		return 0;
	}

	if (client->irq > 0) {
		ret = devm_request_threaded_irq(dev, client->irq, NULL,
						astro_fusb_irq, IRQF_ONESHOT,
						dev_name(dev), fusb);
		if (ret)
			dev_warn(dev, "irq %d: %d, polling only\n", client->irq, ret);
	}

	queue_delayed_work(system_freezable_wq, &fusb->poll,
			   msecs_to_jiffies(FUSB_POLL_MS));
	return 0;
}

static void astro_fusb_remove(struct i2c_client *client)
{
	struct astro_fusb *fusb = i2c_get_clientdata(client);

	usb_role_switch_unregister(fusb->arb_sw);
	cancel_delayed_work_sync(&fusb->poll);
	mutex_lock(&fusb->lock);
	if (fusb->left_host)
		astro_fusb_left_detach(fusb);
	mutex_unlock(&fusb->lock);
	if (fusb->role_sw)
		usb_role_switch_put(fusb->role_sw);
}

static const struct of_device_id astro_fusb_of_match[] = {
	{ .compatible = "planet,astro-fusb301a" },
	{ }
};
MODULE_DEVICE_TABLE(of, astro_fusb_of_match);

static struct i2c_driver astro_fusb_driver = {
	.driver = {
		.name = "astro-fusb301a",
		.of_match_table = astro_fusb_of_match,
	},
	.probe = astro_fusb_probe,
	.remove = astro_fusb_remove,
};
module_i2c_driver(astro_fusb_driver);

MODULE_DESCRIPTION("Planet Astro left USB-C port (FUSB301A) host role");
MODULE_LICENSE("GPL");
