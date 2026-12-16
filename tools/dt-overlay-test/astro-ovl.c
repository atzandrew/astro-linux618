// SPDX-License-Identifier: GPL-2.0
/*
 * astro-ovl: apply a built-in device-tree overlay on load, remove it on
 * unload. Test tool only (tools/dt-overlay-test/README.md): lets new board
 * nodes be tried on the running Astro without flashing a boot image.
 */
#include <linux/module.h>
#include <linux/of.h>
#include <linux/device.h>
#include <linux/platform_device.h>
#include <linux/property.h>
#include <linux/string.h>

/*
 * attach=<platform device name prefix>,<node path>: give an existing device
 * (e.g. an MFD cell created without a node) the overlay's node, so its driver
 * can be loaded afterwards and find its interrupts and child nodes.
 */
static char *attach;
module_param(attach, charp, 0444);
static struct device *attached;

static int match_prefix(struct device *dev, const void *data)
{
	return !strncmp(dev_name(dev), data, strlen(data));
}

static void astro_ovl_attach(void)
{
	char buf[128], *path;
	struct device_node *np;
	struct device *dev;

	if (!attach || strscpy(buf, attach, sizeof(buf)) < 0)
		return;
	path = strchr(buf, ',');
	if (!path)
		return;
	*path++ = 0;
	np = of_find_node_by_path(path);
	dev = bus_find_device(&platform_bus_type, NULL, buf, match_prefix);
	if (!np || !dev) {
		pr_err("astro-ovl: attach %s -> %s: not found\n", buf, path);
		of_node_put(np);
		put_device(dev);
		return;
	}
	device_set_node(dev, of_fwnode_handle(np));
	attached = dev;
	pr_info("astro-ovl: %s now has %pOF\n", dev_name(dev), np);
}

extern const u8 astro_sym_dtbo[];
extern const u8 astro_sym_dtbo_end[];
extern const u8 astro_ovl_dtbo[];
extern const u8 astro_ovl_dtbo_end[];

static int sym_id, ovcs_id;

static int __init astro_ovl_init(void)
{
	int ret = of_overlay_fdt_apply(astro_sym_dtbo,
				       astro_sym_dtbo_end - astro_sym_dtbo,
				       &sym_id, NULL);

	pr_info("astro-ovl: symbols: %d (ovcs %d)\n", ret, sym_id);
	if (ret)
		return ret;
	ret = of_overlay_fdt_apply(astro_ovl_dtbo,
				       astro_ovl_dtbo_end - astro_ovl_dtbo,
				       &ovcs_id, NULL);
	pr_info("astro-ovl: apply %zu bytes: %d (ovcs %d)\n",
		(size_t)(astro_ovl_dtbo_end - astro_ovl_dtbo), ret, ovcs_id);
	if (ret)
		of_overlay_remove(&sym_id);
	else
		astro_ovl_attach();
	return ret;
}

static void __exit astro_ovl_exit(void)
{
	int ret;

	if (attached) {
		device_set_node(attached, NULL);
		put_device(attached);
	}
	ret = of_overlay_remove(&ovcs_id);

	pr_info("astro-ovl: remove: %d, symbols: %d\n", ret,
		of_overlay_remove(&sym_id));
}

module_init(astro_ovl_init);
module_exit(astro_ovl_exit);
MODULE_DESCRIPTION("Astro runtime DT overlay test loader");
MODULE_LICENSE("GPL");
