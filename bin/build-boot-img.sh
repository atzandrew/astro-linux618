#!/usr/bin/env bash
# Pack out/boot.img (for the `boot_a` partition): out/Image.gz +
# out/mt6873-planet-astro.dtb (bin/build-kernel.sh) + a busybox initramfs
# from initramfs/ + the boot cmdline below, as an Android boot header v2
# image laid out like stock (bin/mkbootimg.py).
#
#   bin/build-boot-img.sh
#   EXTRA_CMDLINE=astro.wdtest=1 OUTNAME=boot-wdtest.img bin/build-boot-img.sh
#
# BUSYBOX=/path/to/static/busybox overrides the host's /usr/bin/busybox
# (must be a static aarch64 binary).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/out"
BUSYBOX="${BUSYBOX:-/usr/bin/busybox}"
DTB="$OUT/mt6873-planet-astro.dtb"
DTC="$ROOT/build/obj/scripts/dtc/dtc"
# boot_a is 0x2800000 bytes (GPT, docs/p0-findings.md). The image is padded
# to the full partition (by the AVB footer, below), so no stale stock data
# is left behind it.
BOOT_PART_SIZE=$((0x2800000))

# Header cmdline. LK puts its own arguments around it:
#  - bootopt= is parsed by LK itself and must stay (Gemini lesson; stock
#    Astro value).
#  - console=tty0 again so the framebuffer is the preferred console.
#  - *_ignore_unused: keep LK's display clocks, power and rails on.
#  - cma=256M: kept from display Stage 3 (no IOMMU, every buffer from
#    CMA). Since DI1 the display is behind the M4U; trim later.
#  - fbcon=rotate:1: the panel is portrait (1080x2340); with the slider
#    open the console is upright at rotate 1 (user, 2026-11-25) and fills
#    146x33 with TER16x32.
#  - cpuidle.off=1: mainline MT8192 idle states are unproven on the vendor
#    ATF; WFI only until a CPU idle test.
#  - panic=10 + oops=panic: an oops becomes a panic. PSCI reboot is not
#    trusted (vendor ATF); the hardware watchdog, fed only while healthy,
#    is what resets the board (AGENTS.md rule 5).
#  - ramoops.*: the vendor pstore region LK reserves (mblock "pstore",
#    0x4d010000 +0xe0000, map:0), Cosmo layout. Whether it survives a
#    watchdog reset (LK sets ddr_rsv = yes) is still to be tested.
#  - g_ether.*: fixed, locally administered MACs for the USB bring-up
#    network (init: Astro 10.15.21.1, host .2 by DHCP).
CMDLINE="bootopt=64S3,32N2,64N2 log_buf_len=4M console=tty0 clk_ignore_unused pd_ignore_unused regulator_ignore_unused cpuidle.off=1 cma=256M fbcon=rotate:1 fbcon=font:TER16x32 consoleblank=0 loglevel=7 panic=10 oops=panic ramoops.mem_address=0x4d010000 ramoops.mem_size=0xe0000 ramoops.record_size=0x1000 ramoops.console_size=0x40000 ramoops.pmsg_size=0x10000 g_ether.dev_addr=42:00:15:21:01:01 g_ether.host_addr=42:00:15:21:01:00"

# EXTRA_CMDLINE is appended (astro.wdtest=1, astro.dispdump=1); OUTNAME
# names the image (default boot.img).
CMDLINE="$CMDLINE${EXTRA_CMDLINE:+ $EXTRA_CMDLINE}"
OUTNAME="${OUTNAME:-boot.img}"

file -L "$BUSYBOX" | grep -q "aarch64.*statically linked" \
	|| { echo "$BUSYBOX is not a static aarch64 binary" >&2; exit 1; }
[[ -f "$OUT/Image.gz" && -f "$DTB" ]] || { echo "run bin/build-kernel.sh first" >&2; exit 1; }

# AGENTS.md rule 5: never pack an image that can strand the device.
# On the MT6359P the power-key reset lives in STRUP_CON12 (0xa12); mainline
# mtk-pmic-keys does read-modify-write on 0x14c, a different register on
# this PMIC (docs/pmic-plan.md). Allowed shape (step 2, image B): pwrap
# enabled only with our delta (real INT_FLG/INT_CLR, no WDT_SRC write),
# one child "mediatek,mt6359" whose only child is "keys"
# (mediatek,mt6359-keys, only a "power" key, long-press mode 1 = stock,
# 8 s), the keys driver only with our MT6359P delta, and no other MT6359
# function driver in the kernel.
# Step 3 image A adds "adc" (mediatek,mt6359-auxadc, shunt 5 mOhm, nothing
# else) and the AUXADC driver, pinned by sha256 to the audited source
# (docs/pmic-plan.md step 3: reset 0xf90 under key 0xfb4, requests
# 0x1108/0x110a, IMP0 0x1208; no STRUP). Any change re-opens the audit.
AUXADC_SHA=1468d6538002322c80f5847d45e656a728d64036522787d892d524c495342675
# Wi-Fi W2 (docs/wifi-stock.md "W2 pre-flash check"): the MT6359 regulator
# driver (module only) with exactly the five CONSYS rails described, and
# SCPSYS power domains with the spm node reduced to CONN (KEEP_DEFAULT_OFF).
# Both sources pinned as audited (unmodified v6.18.58).
REG6359_SHA=86b9d129c5664aa280fdd7837c7c5bdad96b49096a764bb368b5e1bf97821841
PMDOM_SHA=c09a53aa35cf898ea8f8d05bf3a2676656a36819491496531dc7e15bfe28961a
PMDOM8192_SHA=776ce01e0eac0f24a9eb3257b7f13d55af0839410adac69417f6510a0dfe3e6b
# GPU G-S1: audited SPMI / MT6315 sources (unmodified v6.18.58).
MT6315_SHA=3c3cfcbf91795a7ecb08fe3f00c9c1ba69d987315f5ce1c6704f97fa733a611a
PMIF_SHA=8ddb83ad364c2d530f049e974c87f818abb22cac29cd20aa9b05131f22a1201d
# GPU G-S2: audited panfrost core-mask delta.
PANFROST_GPU_SHA=861feb65c26bfefd4ad196e1e8ad4854ae342cd453bb58e401ae658368a50e20
# Power-off: audited MT6359 power-off driver and its MFD cell.
PWRC_SHA=b6d001aca1a2d64598c0837251387dc3cfbe84e023d0b445a12ddfc11036a0ac
MT6397_CORE_SHA=b738f1720b55324dcd461bbc64e14a20e936cbaf371b319fb03698d5b866e8be
# Touch: audited GT9897 entry in the Goodix Berlin I2C driver.
GOODIX_I2C_SHA=deccdd921168e635e83aa31547fc2e8b9b985337e275393017b90d25a8fef39f
GOODIX_CORE_SHA=aa897b60353dce96be21273f841debde6fa4536f964e5006d6991153860413ff
# Thermal T-S1: audited LVTS delta (MT6873 vendor sequence).
LVTS_SHA=de9e97ac7450d4edccd0af06010a67c9ae9df5679b4cf1dab815ea8ab83572fd
# Display Stage 3: audited SH8802B panel driver (stock init/off/brightness only).
PANEL_SHA=d0d8fdd34e649fdeedee4c737e168482cfd032d7a33c2df362e559342170506b  # a76a5a4 (2026-11-29): mode HFP 80, 60 Hz (timing only; init/off/brightness unchanged)
SCP_SHA=2b29e1a7c0c3de1a72bc9b0935b401146090c40b089600c0d3154691ef3e66e4  # video V1: unmodified v6.18.58
IOMMU_SHA=1b12302bcec88f332447ca9f1e8920e1d37e40da358a5496beb856ff7649dd9e  # video I1: unmodified v6.18.58
SMI_SHA=c25de7af65d3bfea04f0e10bb98861b501ec64d414f5dc56b4b8ca3d1dfdfcc5  # v6.18.58 + bind-race guard (kernel/delta, 2026-12-15: resume skips config_port until the M4U binds the larb)
RTC_SHA=690d0297fe13f55e8d2c6b6a2ad324de7d592c37f1c72a87516720d7d4b8a8ea  # RTC 2026-12-16: v6.18.58 rtc-mt6397.c + vendor year base 1968 (Cosmo delta)
RTC_H_SHA=02ed238f6615386fbd5928c8350c4d6d56fb51182e13c548e5f8164712310ee8  # its mfd/mt6397/rtc.h (+ year_offset)
# Audio A1 (docs/audio-stock.md "What the PMIC sees"): the MT6359 codec
# (v6.18.58 + A1c volume delta: probe and DAPM write only the audio block
# 0x2300-0x26ff plus pad/GPIO-mode 0x32-0xe8 and DCXO_CW12 0x7a8) and the
# MT8192 machine driver with the MT6359-only variant (MTKAIF calibration
# through the codec's exported helpers).
MT6359_CODEC_SHA=11e15219569beb898a255125b6f9ecec6fc8f06a4bcd58242903b345f57a77f7  # A1c: playback volume controls inverted to match the TLV, HP gain default 0 dB (vendor)
MT6359_CODEC_H_SHA=c172b55ade7ebb396e531e4469d7d838b1452287171225887a1224508b0542d2
MT8192_MACH_SHA=00dcb5754a7bc78f382c00e366ece31a16fd17aeb45e785b5e8e0f808e670033
refuse() { echo "REFUSING ($1): AGENTS.md rule 5" >&2; exit 1; }

# LK applies dtbo_a to this DTB too (display test 1): dtbo/astro-lk.dts
# targets odm, pio, mtkfb, dispsys_config, dsi0, gpio. pio and dsi0 are
# mainline labels of the real pinctrl and DSI nodes, so their __symbols__
# entries are pointed at the inert /lk-sink stand-ins instead (Linux does
# not read __symbols__; only overlay appliers do).
BOOT_DTB="$OUT/mt6873-planet-astro.boot.dtb"
"$DTC" -q -I dtb -O dts "$DTB" \
	| sed -e 's|^\t\tpio = "/soc/pinctrl@10005000";|\t\tpio = "/lk-sink/pio";|' \
	      -e 's|^\t\tdsi0 = "/soc/dsi@14010000";|\t\tdsi0 = "/lk-sink/dsi0";|' \
	| "$DTC" -q -I dts -O dtb -o "$BOOT_DTB"
DTS_TEXT="$("$DTC" -q -I dtb -O dts "$BOOT_DTB")"
SYMS="$(awk '/__symbols__ \{/,/^\t\};/' <<<"$DTS_TEXT")"
for s in odm pio mtkfb dispsys_config dsi0 gpio; do
	grep -qE "^\s+$s = \"/lk-sink/" <<<"$SYMS" || refuse "__symbols__ $s does not point into /lk-sink"
done
# The LK overlay must apply to the boot DTB and land only in /lk-sink.
LKDTBO="$OUT/astro-lk.dtbo"
[[ -f "$LKDTBO" ]] || { echo "run bin/build-dtbo.sh first" >&2; exit 1; }
"$ROOT/build/obj/scripts/dtc/fdtoverlay" -i "$BOOT_DTB" -o "$OUT/boot-overlay-check.dtb" "$LKDTBO" \
	|| refuse "dtbo/astro-lk overlay does not apply to the boot DTB (LK would stop)"
OV="$("$DTC" -q -I dtb -O dts "$OUT/boot-overlay-check.dtb")"
REAL_DSI="$(awk '/^\t\tdsi@14010000 \{/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$OV")"
BOOT_DSI="$(awk '/^\t\tdsi@14010000 \{/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
[[ "$REAL_DSI" == "$BOOT_DSI" ]] || refuse "LK overlay changed the real DSI node"
grep -qE 'panel[123]@0|sh8802b,vdo|vt,' <<<"$REAL_DSI" && refuse "stock panel nodes in the real DSI node"
# Display Stage 3: the real DSI node is either disabled, or enabled with
# exactly one child, our SH8802B panel (docs/display-stock.md).
if ! grep -q 'status = "disabled"' <<<"$REAL_DSI"; then
	[[ "$(grep -cP '^\t\t\t[a-z][^ ]* \{$' <<<"$REAL_DSI")" == 2 ]] \
		&& grep -qP '^\t\t\tpanel@0 \{$' <<<"$REAL_DSI" \
		&& grep -q 'compatible = "shenghe,sh8802b";' <<<"$REAL_DSI" \
		|| refuse "real DSI enabled with something other than panel@0 shenghe,sh8802b"
fi
grep -q 'lcm_rst_out' <<<"$(awk '/^\t\tpinctrl@10005000 \{/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$OV")" \
	&& refuse "LK overlay landed on the real pinctrl node"
echo "LK overlay applies to the boot DTB and lands in /lk-sink only"
KCONF="$ROOT/build/obj/.config"
# The pwrap node (tabs: soc child at depth 2, its children at depth 3+).
PWRAP_NODE="$(awk '/^\t\tpwrap@10026000 \{/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
[[ -n "$PWRAP_NODE" ]] || refuse "pwrap node not found"
if grep -q 'status = "disabled"' <<<"$PWRAP_NODE"; then
	grep -qE '"mediatek,mt6359[^"]*"' <<<"$DTS_TEXT" && refuse "mt6359 node with pwrap disabled"
	grep -qE '^CONFIG_MTK_PMIC_WRAP=' "$KCONF" && refuse "pwrap driver without a pwrap node"
else
	PW_SRC="$ROOT/build/src/drivers/soc/mediatek/mtk-pmic-wrap.c"
	grep -q 'wdt_src = 0: the SoC has no WDT_SRC_EN register' "$PW_SRC" \
		&& grep -qE '\[PWRAP_INT_FLG\] =\s+0x450' "$PW_SRC" \
		|| refuse "pwrap enabled without the mt6873 pwrap delta"
	# Exactly one child, the PMIC, and nothing below it.
	[[ "$(grep -cP '^\t\t\t[a-z][^ ]* \{$' <<<"$PWRAP_NODE")" == 1 ]] || refuse "pwrap has other than one child"
	grep -qP '^\t\t\tpmic \{$' <<<"$PWRAP_NODE" || refuse "pwrap child is not pmic"
	grep -q 'compatible = "mediatek,mt6359";' <<<"$PWRAP_NODE" || refuse "pwrap child is not mediatek,mt6359"
	# PMIC children: none, "keys", "adc", or both.
	KIDS="$(grep -P '^\t\t\t\t[a-z][^ ]* \{$' <<<"$PWRAP_NODE" | tr -d '\t' | sort | tr '\n' ' ')"
	# Power-off: pwrc only with the audited driver built in, exactly its
	# compatible and the TOPRGU phandle (= the watchdog node).
	if [[ "$KIDS" == *"pwrc { "* ]]; then
		grep -qE '^CONFIG_POWER_RESET_MT6359=y' "$KCONF" || refuse "pwrc node without the MT6359 power-off driver"
		[[ "$(sha256sum < "$ROOT/build/src/drivers/power/reset/mt6359-poweroff.c" | cut -d' ' -f1)" == "$PWRC_SHA" ]] \
			&& [[ "$(sha256sum < "$ROOT/build/src/drivers/mfd/mt6397-core.c" | cut -d' ' -f1)" == "$MT6397_CORE_SHA" ]] \
			|| refuse "mt6359-poweroff / mt6397-core is not the audited source"
		PWRC_NODE="$(awk '/^\t\t\t\tpwrc \{$/{f=1} f{print} f&&/^\t\t\t\t};$/{exit}' <<<"$PWRAP_NODE")"
		WDT_PH="$(awk '/^\t\twatchdog@10007000 \{$/{f=1} f&&/phandle = /{print $3; exit}' <<<"$DTS_TEXT" | tr -d ';')"
		[[ "$(grep -oP '^\t\t\t\t\t\K.*;$' <<<"$PWRC_NODE" | tr '\n' '|')" == "compatible = \"mediatek,mt6359-pwrc\";|mediatek,toprgu = $WDT_PH;|" ]] \
			|| refuse "pwrc node is not exactly compatible + toprgu = watchdog"
		KIDS="${KIDS/pwrc \{ /}"
	fi
	# Audio A1: audio-codec holds properties only (the codec cell binds
	# by name): exactly the compatible, two-wire DMIC mode and the three
	# mic types (ACC, DCC, ACC).
	if [[ "$KIDS" == *"audio-codec { "* ]]; then
		CODEC_NODE="$(awk '/^\t\t\t\taudio-codec \{$/{f=1} f{print} f&&/^\t\t\t\t};$/{exit}' <<<"$PWRAP_NODE")"
		[[ "$(grep -oP '^\t\t\t\t\t\K.*;$' <<<"$CODEC_NODE" | grep -v '^phandle = ' | tr '\n' '|')" \
			== 'compatible = "mediatek,mt6359-codec";|mediatek,dmic-mode = <0x00>;|mediatek,mic-type-0 = <0x01>;|mediatek,mic-type-1 = <0x03>;|mediatek,mic-type-2 = <0x01>;|' ]] \
			|| refuse "audio-codec node is not exactly the A1 one"
		grep -qP '^\t\t\t\t\t[a-z][^ ]* \{$' <<<"$CODEC_NODE" && refuse "audio-codec has child nodes"
		KIDS="${KIDS/audio-codec \{ /}"
	fi
	# RTC (2026-12-16): rtc-mt6397 built in, pinned (writes only the RTC
	# block 0x588-0x5c8: time, alarm, IRQ enable, write trigger), node
	# exactly compatible + the vendor year base.
	if [[ "$KIDS" == *"rtc { "* ]]; then
		grep -qE '^CONFIG_RTC_DRV_MT6397=y' "$KCONF" || refuse "rtc node without the built-in rtc-mt6397"
		[[ "$(sha256sum < "$ROOT/build/src/drivers/rtc/rtc-mt6397.c" | cut -d' ' -f1)" == "$RTC_SHA" ]] \
			&& [[ "$(sha256sum < "$ROOT/build/src/include/linux/mfd/mt6397/rtc.h" | cut -d' ' -f1)" == "$RTC_H_SHA" ]] \
			|| refuse "rtc-mt6397.c / mt6397 rtc.h is not the audited source"
		RTC_NODE="$(awk '/^\t\t\t\trtc \{$/{f=1} f{print} f&&/^\t\t\t\t};$/{exit}' <<<"$PWRAP_NODE")"
		[[ "$(grep -oP '^\t\t\t\t\t\K.*;$' <<<"$RTC_NODE" | grep -v '^phandle = ' | tr '\n' '|')" == 'compatible = "mediatek,mt6358-rtc";|mediatek,rtc-year-base-1968;|' ]] \
			|| refuse "rtc node is not exactly compatible + rtc-year-base-1968"
		KIDS="${KIDS/rtc \{ /}"
	fi
	case "$KIDS" in
	""|"keys { "|"adc { "|"adc { keys { "|"adc { keys { regulators { "|"keys { regulators { "|"regulators { "|"adc { regulators { ") ;;
	*) refuse "mt6359 node has children other than adc/keys/regulators: $KIDS" ;;
	esac
	if [[ "$KIDS" == *"regulators {"* ]]; then
		REGS_NODE="$(awk '/^\t\t\t\tregulators \{$/{f=1} f{print} f&&/^\t\t\t\t};$/{exit}' <<<"$PWRAP_NODE")"
		grep -q 'compatible = "mediatek,mt6359-regulator";' <<<"$REGS_NODE" || refuse "regulators is not mediatek,mt6359-regulator"
		[[ "$(grep -P '^\t\t\t\t\t[a-z][^ ]* \{$' <<<"$REGS_NODE" | tr -d '\t' | sort | tr '\n' ' ')" \
			== "ldo_vcn13 { ldo_vcn18 { ldo_vcn33_1_bt { ldo_vcn33_1_wifi { ldo_vcn33_2_wifi { ldo_vsram_proc1 { ldo_vsram_proc2 { " ]] \
			|| refuse "regulators node describes rails other than the five CONSYS LDOs + vsram_proc1/2"
		# cpufreq C4: the two CPU SRAM rails (0.75-1.0 V), exactly the audited constraints
		for b in ldo_vsram_proc1 ldo_vsram_proc2; do
			VSP="$(awk -v r="$b" '$0 ~ "^\t\t\t\t\t"r" \\{$"{f=1} f{print} f&&/^\t\t\t\t\t};$/{exit}' <<<"$REGS_NODE" \
				| grep -oP '^\t\t\t\t\t\t\K.*;$' | grep -v '^phandle = ' | tr '\n' '|')"
			[[ "$VSP" == "regulator-name = \"${b#ldo_}\";|regulator-min-microvolt = <0xb71b0>;|regulator-max-microvolt = <0xf4240>;|regulator-ramp-delay = <0x30d4>;|regulator-always-on;|" ]] \
				|| refuse "$b constraints are not the audited C4 ones: $VSP"
		done
		# the CONSYS rails: everything below applies to them only
		REGS_NODE="$(awk '/^\t\t\t\t\tldo_vsram_proc[12] \{$/{f=1} !f{print} f&&/^\t\t\t\t\t};$/{f=0}' <<<"$REGS_NODE")"
		grep -qE 'regulator-(always-on|boot-on)|regulator-initial|regulator-pull-down|regulator-allowed-modes|regulator-over-current|regulator-active-discharge|regulator-ramp' <<<"$REGS_NODE" \
			&& refuse "regulators node sets something beyond name/min/max"
		# every property line in a rail: name, min, max, phandle - nothing else
		[[ -z "$(grep -P '^\t\t\t\t\t\t' <<<"$REGS_NODE" | grep -vE 'regulator-name = |regulator-(min|max)-microvolt = |phandle = ')" ]] \
			|| refuse "a CONSYS rail node has properties beyond name/min/max"
		chk_rail() { # node name min max
			local n
			n="$(awk -v r="$1" '$0 ~ "^\t\t\t\t\t"r" \\{$"{f=1} f{print} f&&/^\t\t\t\t\t};$/{exit}' <<<"$REGS_NODE")"
			grep -q "regulator-min-microvolt = <$2>;" <<<"$n" && grep -q "regulator-max-microvolt = <$3>;" <<<"$n" \
				|| refuse "$1 voltage range is not the audited one"
		}
		chk_rail ldo_vcn18 0x1b7740 0x1b7740        # 1.8 V (fixed LDO)
		chk_rail ldo_vcn13 0x13d620 0x13d620        # 1.3 V = LK's VOSEL 4
		chk_rail ldo_vcn33_1_bt 0x325aa0 0x3567e0   # 3.3-3.5 V (LK: 3.5)
		chk_rail ldo_vcn33_1_wifi 0x325aa0 0x3567e0
		chk_rail ldo_vcn33_2_wifi 0x325aa0 0x3567e0
	fi
	if [[ "$KIDS" == *"adc {"* ]]; then
		ADC_NODE="$(awk '/^\t\t\t\tadc \{$/{f=1} f{print} f&&/^\t\t\t\t};$/{exit}' <<<"$PWRAP_NODE")"
		[[ "$(grep -cP '^\t\t\t\t\t' <<<"$ADC_NODE")" == 4 ]] \
			&& grep -q 'compatible = "mediatek,mt6359-auxadc";' <<<"$ADC_NODE" \
			&& grep -q '#io-channel-cells = <0x01>;' <<<"$ADC_NODE" \
			&& grep -q 'shunt-resistor-micro-ohms = <0x1388>;' <<<"$ADC_NODE" \
			&& grep -qP '^\t\t\t\t\tphandle = ' <<<"$ADC_NODE" \
			|| refuse "adc node is not exactly the step 3A auxadc"
	fi
	if [[ "$KIDS" == *"keys {"* ]]; then
		KEYS_NODE="$(awk '/^\t\t\t\tkeys \{$/{f=1} f{print} f&&/^\t\t\t\t};$/{exit}' <<<"$PWRAP_NODE")"
		grep -q 'compatible = "mediatek,mt6359-keys";' <<<"$KEYS_NODE" || refuse "keys is not mediatek,mt6359-keys"
		[[ "$(grep -P '^\t\t\t\t\t[a-z][^ ]* \{$' <<<"$KEYS_NODE" | tr -d '\t')" == "power {" ]] \
			|| refuse "keys node has keys other than power"
		grep -q 'mediatek,long-press-mode = <0x01>;' <<<"$KEYS_NODE" || refuse "long-press-mode is not 1 (stock one-key reset)"
		grep -q 'power-off-time-sec = <0x08>;' <<<"$KEYS_NODE" || refuse "power-off-time-sec is not 8 (stock)"
	fi
fi
if grep -qE 'mediatek,mt63[0-9]+-keys|long-press-mode' <<<"$DTS_TEXT"; then
	[[ -n "${KEYS_NODE:-}" ]] || refuse "PMIC keys/long-press outside the checked keys node"
	[[ "$(grep -cE 'mediatek,mt63[0-9]+-keys' <<<"$DTS_TEXT")" == 1 ]] || refuse "more than one PMIC keys node"
fi
if grep -qE '^CONFIG_KEYBOARD_MTK_PMIC=' "$KCONF"; then
	KEYS_SRC="$ROOT/build/src/drivers/input/keyboard/mtk-pmic-keys.c"
	grep -q 'define MT6359P_STRUP_CON12		0xa12' "$KEYS_SRC" \
		&& grep -q 'mtk_pmic_regs = &mt6359p_regs;' "$KEYS_SRC" \
		|| refuse "PMIC keys driver without the MT6359P delta"
fi
if grep -qE '^CONFIG_MEDIATEK_MT6359_AUXADC=' "$KCONF"; then
	[[ -n "${ADC_NODE:-}" ]] || refuse "AUXADC driver without the checked adc node"
	[[ "$(sha256sum < "$ROOT/build/src/drivers/iio/adc/mt6359-auxadc.c" | cut -d' ' -f1)" == "$AUXADC_SHA" ]] \
		|| refuse "mt6359-auxadc.c is not the audited step 3A source"
fi
grep -qE 'mediatek,mt63[0-9]+-auxadc' <<<"$DTS_TEXT" && [[ -z "${ADC_NODE:-}" ]] \
	&& refuse "PMIC auxadc outside the checked adc node"
if grep -qE '^CONFIG_REGULATOR_MT6359=' "$KCONF"; then
	grep -qE '^CONFIG_REGULATOR_MT6359=m$' "$KCONF" || refuse "REGULATOR_MT6359 built in (module only)"
	[[ -n "${REGS_NODE:-}" ]] || refuse "MT6359 regulator driver without the checked regulators node"
	[[ "$(sha256sum < "$ROOT/build/src/drivers/regulator/mt6359-regulator.c" | cut -d' ' -f1)" == "$REG6359_SHA" ]] \
		|| refuse "mt6359-regulator.c is not the audited W2 source"
fi
grep -q 'compatible = "mediatek,mt6359-regulator";' <<<"$DTS_TEXT" && [[ -z "${REGS_NODE:-}" ]] \
	&& refuse "MT6359 regulators outside the checked node"
# SCPSYS power domains (Wi-Fi W2): CONN (KEEP_DEFAULT_OFF). Display Stage 2
# (docs/display-stock.md): + DISP (MT8192_POWER_DOMAIN_DISP = 9), already
# on from LK, with no child domain (each child would be powered on at
# probe). Nothing else may be listed.
SPM_NODE="$(awk '/^\t\t\tpower-controller \{$/{f=1} f{print} f&&/^\t\t\t};$/{exit}' <<<"$DTS_TEXT")"
if grep -qE '^CONFIG_MTK_SCPSYS_PM_DOMAINS=y' "$KCONF"; then
	[[ -n "$SPM_NODE" ]] || refuse "SCPSYS power domains on but no spm node"
	# GPU G-S2 (docs/gpu-stock.md): + MFG0 (2) with MFG1 (3) and MFG2-6
	# (4-8) under it, no domain-supply (rails stay as LK left them).
	TOP="$(grep -oP '^\t\t\t\t\K[a-z][^ ]*(?= \{$)' <<<"$SPM_NODE" | sort | tr '\n' ' ')"
	# Audio A1: + AUDIO (0), no child, no domain-supply (checked below).
	[[ "$TOP" == "power-domain@0 power-domain@1 power-domain@2 power-domain@9 " ]] \
		|| refuse "spm top-level domains are not AUDIO (0), CONN (1), MFG0 (2), DISP (9): $TOP"
	ALL="$(grep -oP 'power-domain@\K[0-9a-f]+(?= \{$)' <<<"$SPM_NODE" | sort -n | tr '\n' ' ')"
	# Video V1 (docs/video-stock.md): + VDEC (15) under DISP, VDEC2 (16)
	# under VDEC; nothing else under DISP (checked below).
	[[ "$ALL" == "0 1 2 3 4 5 6 7 8 9 15 16 " ]] || refuse "spm domains are not exactly AUDIO, CONN, MFG0-6, DISP, VDEC, VDEC2: $ALL"
	AUD_NODE="$(awk '/^\t\t\t\tpower-domain@0 \{$/{f=1} f{print} f&&/^\t\t\t\t};$/{exit}' <<<"$SPM_NODE")"
	grep -q 'power-domain@[0-9a-f]* {' <<<"$(tail -n +2 <<<"$AUD_NODE")" && refuse "AUDIO has child domains"
	grep -q 'domain-supply' <<<"$AUD_NODE" && refuse "AUDIO has a domain-supply"
	DISP_NODE="$(awk '/^\t\t\t\tpower-domain@9 \{$/{f=1} f{print} f&&/^\t\t\t\t};$/{exit}' <<<"$SPM_NODE")"
	DISP_KIDS="$(grep -oP '^\t\t\t\t\tpower-domain@\K[0-9a-f]+(?= \{$)' <<<"$DISP_NODE" | tr '\n' ' ')"
	[[ "$DISP_KIDS" == "15 " ]] || refuse "DISP children are not exactly VDEC: $DISP_KIDS"
	VDEC_KIDS="$(grep -oP '^\t\t\t\t\t\tpower-domain@\K[0-9a-f]+(?= \{$)' <<<"$DISP_NODE" | tr '\n' ' ')"
	[[ "$VDEC_KIDS" == "16 " ]] || refuse "VDEC children are not exactly VDEC2: $VDEC_KIDS"
	grep -q 'domain-supply' <<<"$DISP_NODE" && refuse "DISP/VDEC/VDEC2 has a domain-supply"
	# G-S3: one domain-supply, on MFG0 (power-domain@2 at the top level),
	# checked against the vgpu phandle in the GPU section below.
	[[ "$(grep -c 'domain-supply' <<<"$SPM_NODE")" -le 1 ]] || refuse "more than one domain-supply"
	MFG0_SUPPLY="$(awk '/^\t\t\t\tpower-domain@2 \{$/{f=1} f&&/^\t\t\t\t\tdomain-supply = /{print $3} f&&/^\t\t\t\t};$/{exit}' <<<"$SPM_NODE" | tr -d ';')"
	[[ "$(grep -c 'domain-supply' <<<"$SPM_NODE")" == "$([[ -n "$MFG0_SUPPLY" ]] && echo 1 || echo 0)" ]] \
		|| refuse "a domain-supply outside MFG0"
	[[ "$(sha256sum < "$ROOT/build/src/drivers/pmdomain/mediatek/mtk-pm-domains.c" | cut -d' ' -f1)" == "$PMDOM_SHA" ]] \
		&& [[ "$(sha256sum < "$ROOT/build/src/drivers/pmdomain/mediatek/mt8192-pm-domains.h" | cut -d' ' -f1)" == "$PMDOM8192_SHA" ]] \
		|| refuse "mtk-pm-domains / mt8192 table is not the audited W2 source"
	awk '/\[MT8192_POWER_DOMAIN_CONN\]/{f=1;next} f&&/\[MT8192_POWER_DOMAIN_/{exit} f' \
		"$ROOT/build/src/drivers/pmdomain/mediatek/mt8192-pm-domains.h" \
		| grep -q 'MTK_SCPD_KEEP_DEFAULT_OFF' || refuse "CONN domain is not KEEP_DEFAULT_OFF"
fi
# RTC_DRV_MT6397: allowed since 2026-12-16 with the pinned source and the
# exact rtc node (checked with the PMIC children above); it binds only to
# that node.
for c in SND_SOC_MT6359_ACCDET; do
	grep -qE "^CONFIG_$c=" "$KCONF" && refuse "CONFIG_$c set (MT6359 function driver)"
done
grep -q '"mediatek,mt6359-accdet"' <<<"$DTS_TEXT" && refuse "mt6359-accdet node (ACCDET not audited yet)"
# Audio A1: the MT6359 codec only as a module, with its properties node,
# pinned sources, and the AFE's only TOPRGU use = SWSYSRST bit 17 (vendor
# MTK_WDT_SWSYS_RST_AUDIO_RST).
if grep -qE '^CONFIG_SND_SOC_MT6359=' "$KCONF"; then
	grep -qE '^CONFIG_SND_SOC_MT6359=m$' "$KCONF" || refuse "SND_SOC_MT6359 built in (module only)"
	[[ -n "${CODEC_NODE:-}" ]] || refuse "MT6359 codec driver without the checked audio-codec node"
	[[ "$(sha256sum < "$ROOT/build/src/sound/soc/codecs/mt6359.c" | cut -d' ' -f1)" == "$MT6359_CODEC_SHA" ]] \
		&& [[ "$(sha256sum < "$ROOT/build/src/sound/soc/codecs/mt6359.h" | cut -d' ' -f1)" == "$MT6359_CODEC_H_SHA" ]] \
		&& [[ "$(sha256sum < "$ROOT/build/src/sound/soc/mediatek/mt8192/mt8192-mt6359-rt1015-rt5682.c" | cut -d' ' -f1)" == "$MT8192_MACH_SHA" ]] \
		|| refuse "mt6359 codec / mt8192 machine driver is not the audited A1 source"
	AFE_NODE="$(awk '/^\t\t\tmt8192-afe-pcm \{$/{f=1} f{print} f&&/^\t\t\t};$/{exit}' <<<"$DTS_TEXT")"
	AFE_WDT_PH="$(awk '/^\t\twatchdog@10007000 \{$/{f=1} f&&/phandle = /{print $3; exit}' <<<"$DTS_TEXT" | tr -d ';<>')"
	grep -qF "resets = <$AFE_WDT_PH 0x11>;" <<<"$AFE_NODE" || refuse "AFE resets is not TOPRGU bit 17 (audio)"
fi
grep -q 'compatible = "mediatek,mt6359-codec";' <<<"$DTS_TEXT" && [[ -z "${CODEC_NODE:-}" ]] \
	&& refuse "MT6359 codec node outside the checked one"
# GPU G-S1 (docs/gpu-stock.md): SPMI + MT6315 for reading only. The MT6315s
# carry the CPU and GPU rails: sources pinned (unmodified mainline, audited:
# probe only reads, shutdown = the stock driver's power-off-sequence bit),
# and every MT6315 node must be bare (compatible + reg): no regulator
# constraint the core could apply.
SPMI_NODE="$(awk '/^\t\tspmi@10027000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
if grep -qE '^CONFIG_(SPMI_MTK_PMIF|REGULATOR_MT6315)=' "$KCONF"; then
	[[ "$(sha256sum < "$ROOT/build/src/drivers/regulator/mt6315-regulator.c" | cut -d' ' -f1)" == "$MT6315_SHA" ]] \
		&& [[ "$(sha256sum < "$ROOT/build/src/drivers/spmi/spmi-mtk-pmif.c" | cut -d' ' -f1)" == "$PMIF_SHA" ]] \
		|| refuse "mt6315-regulator / spmi-mtk-pmif is not the audited source"
	[[ -n "$SPMI_NODE" ]] || refuse "SPMI driver without the spmi node"
	grep -q 'compatible = "mediatek,mt6873-spmi";' <<<"$SPMI_NODE" || refuse "spmi node is not mediatek,mt6873-spmi"
	KIDS="$(grep -oP '^\t\t\t\K[a-z][^ ]*(?= \{$)' <<<"$SPMI_NODE" | sort | tr '\n' ' ')"
	[[ "$KIDS" == "pmic@3 pmic@6 pmic@7 " ]] || refuse "spmi children are not exactly pmic@3/6/7: $KIDS"
	# G-S3: MT6315@7 vbuck1 (vgpu) with exactly the audited constraints.
	# cpufreq C4 (docs/cpufreq-stock.md): MT6315@6 vbuck1/vbuck3 (CPU rails)
	# with exactly the audited C4 constraints (0.600-0.925 V = stock FY
	# floor/top, software ramp 12.5 mV/us = stock UP_SRATE, always on).
	# pmic@3 stays bare.
	PMIC7="$(awk '/^\t\t\tpmic@7 \{$/{f=1} f{print} f&&/^\t\t\t};$/{exit}' <<<"$SPMI_NODE")"
	PMIC6="$(awk '/^\t\t\tpmic@6 \{$/{f=1} f{print} f&&/^\t\t\t};$/{exit}' <<<"$SPMI_NODE")"
	OTHERS="$(awk '/^\t\t\tpmic@[67] \{$/{f=1} !f{print} f&&/^\t\t\t};$/{f=0}' <<<"$SPMI_NODE")"
	grep -qP '^\t\t\t\t[a-z#][^=]* \{$' <<<"$OTHERS" && refuse "pmic@3 has child nodes"
	grep -qE 'regulator-|always-on|boot-on' <<<"$OTHERS" && refuse "regulator constraints on pmic@3"
	[[ "$(grep -oP '^\t\t\t\t\t?\K[a-z0-9]+(?= \{$)' <<<"$PMIC6" | tr '\n' ' ')" == "regulators vbuck1 vbuck3 " ]] \
		|| refuse "pmic@6 describes more than regulators/vbuck1/vbuck3"
	for b in vbuck1 vbuck3; do
		VBP="$(awk "/^\t\t\t\t\t$b \{\$/{f=1} f{print} f&&/^\t\t\t\t\t};\$/{exit}" <<<"$PMIC6" \
			| grep -oP '^\t\t\t\t\t\t\K.*;$' | grep -v '^phandle = ' | tr '\n' '|')"
		case $b in
		vbuck1) want='regulator-name = "Vproc_big";|regulator-min-microvolt = <0x927c0>;|regulator-max-microvolt = <0xe1d48>;|regulator-ramp-delay = <0x30d4>;|regulator-always-on;|' ;;
		vbuck3) want='regulator-name = "Vproc_little";|regulator-min-microvolt = <0x927c0>;|regulator-max-microvolt = <0xe1d48>;|regulator-ramp-delay = <0x30d4>;|regulator-always-on;|' ;;
		esac
		[[ "$VBP" == "$want" ]] || refuse "CPU rail pmic@6 $b constraints are not the audited C4 ones: $VBP"
	done
	[[ "$(grep -oP '^\t\t\t\t\t?\K[a-z0-9]+(?= \{$)' <<<"$PMIC7" | tr '\n' ' ')" == "regulators vbuck1 " ]] \
		|| refuse "pmic@7 describes more than regulators/vbuck1"
	VB1="$(awk '/^\t\t\t\t\tvbuck1 \{$/{f=1} f{print} f&&/^\t\t\t\t\t};$/{exit}' <<<"$PMIC7")"
	VB1_PROPS="$(grep -oP '^\t\t\t\t\t\t\K.*;$' <<<"$VB1" | grep -v '^phandle = ' | tr '\n' '|')"
	[[ "$VB1_PROPS" == 'regulator-name = "Vgpu";|regulator-min-microvolt = <0x89544>;|regulator-max-microvolt = <0xb71b0>;|regulator-enable-ramp-delay = <0x100>;|regulator-settling-time-us = <0x28>;|' ]] \
		|| refuse "vgpu (pmic@7 vbuck1) constraints are not the audited ones: $VB1_PROPS"
	VGPU_PH="$(grep -oP '^\t\t\t\t\t\tphandle = \K<0x[0-9a-f]+>' <<<"$VB1")"
	[[ -n "$VGPU_PH" ]] || refuse "vgpu has no phandle"
	[[ "$(grep -c 'compatible = "mediatek,mt6315-regulator";' <<<"$SPMI_NODE")" == 3 ]] || refuse "MT6315 nodes are not the 3 regulator PMICs"
fi
# GPU G-S2/G-S3: panfrost only as a module, pinned core-mask delta, the
# stock MT6873 4-core mask, and only stock rates and vgpu voltages.
GPU_NODE="$(awk '/^\t\tgpu@13000000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
grep -qE '^CONFIG_DRM_PANFROST=y' "$KCONF" && refuse "DRM_PANFROST built in (module only)"
if grep -qE '^CONFIG_DRM_PANFROST=m' "$KCONF"; then
	[[ "$(sha256sum < "$ROOT/build/src/drivers/gpu/drm/panfrost/panfrost_gpu.c" | cut -d' ' -f1)" == "$PANFROST_GPU_SHA" ]] \
		|| refuse "panfrost_gpu.c is not the audited core-mask delta"
	# G-S3: rail = vgpu only (no sram-supply, vsram stays as LK left it),
	# MFG0 supplied by the same vgpu, OPP table = the 22 stock MT6873
	# points (vendor g_opp_table_segment_1 idx 17-38), nothing above.
	grep -q 'sram-supply' <<<"$GPU_NODE" && refuse "GPU node has an sram-supply"
	[[ -n "${VGPU_PH:-}" ]] || refuse "GPU without the audited vgpu node"
	grep -qF "mali-supply = $VGPU_PH;" <<<"$GPU_NODE" || refuse "GPU mali-supply is not vgpu"
	[[ "${MFG0_SUPPLY:-}" == "$VGPU_PH" ]] || refuse "MFG0 domain-supply is not vgpu"
	OPP_PH="$(grep -oP '^\t\t\toperating-points-v2 = \K<0x[0-9a-f]+>' <<<"$GPU_NODE")"
	OPP_NODE="$(awk -v ph="phandle = $OPP_PH;" '/^\t[a-z][^ ]* \{$/{buf=""; f=1} f{buf=buf $0 "\n"} f&&/^\t};$/{if (index(buf, ph)) {printf "%s", buf; exit} f=0}' <<<"$DTS_TEXT")"
	OPP_LIST="$(grep -oP '(opp-hz = <\K0x[0-9a-f]+ 0x[0-9a-f]+|opp-microvolt = <\K0x[0-9a-f]+)' <<<"$OPP_NODE" | paste -d' ' - - | while read -r hi lo uv; do echo "$(( (hi << 32) + lo )):$((uv))"; done | sort -n | tr '\n' ' ')"
	OPP_WANT="358000000:562500 378000000:568750 399000000:575000 420000000:581250 440000000:587500 461000000:593750 482000000:600000 502000000:606250 523000000:612500 543000000:618750 564000000:625000 585000000:631250 605000000:637500 626000000:643750 647000000:650000 667000000:656250 688000000:662500 700000000:668750 712000000:675000 724000000:681250 736000000:687500 748000000:693750 "
	[[ "$OPP_LIST" == "$OPP_WANT" ]] || refuse "GPU OPP table is not the stock MT6873 table: $OPP_LIST"
	grep -qE 'opp-supported-hw|turbo|opp-microvolt-' <<<"$OPP_NODE" && refuse "GPU OPP table has extra properties"
	grep -q 'mediatek,shader-core-mask = <0x00 0x50005>;' <<<"$GPU_NODE" || refuse "GPU node without the stock 4-core mask"
fi
# Thermal T-S1: LVTS only as a module, pinned to the audited MT6873 delta;
# both LVTS nodes only with the MT6873 compatibles; SVS (writes CPU/GPU
# voltage margins) and the old AUXADC thermal driver stay off.
grep -qE '^CONFIG_MTK_LVTS_THERMAL=y' "$KCONF" && refuse "MTK_LVTS_THERMAL built in (module only)"
grep -qE '^CONFIG_MTK_SVS=[ym]' "$KCONF" && refuse "MTK_SVS enabled"
grep -qE '^CONFIG_MTK_SOC_THERMAL=[ym]' "$KCONF" && refuse "MTK_SOC_THERMAL enabled"
LVTS_AP_NODE="$(awk '/^\t\tthermal-sensor@1100b000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
LVTS_MCU_NODE="$(awk '/^\t\tthermal-sensor@11278000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
SVS_NODE="$(awk '/^\t\tsvs@1100bc00 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
grep -q 'status = "okay";' <<<"$SVS_NODE" && refuse "SVS node enabled"
if grep -qE '^CONFIG_MTK_LVTS_THERMAL=m' "$KCONF"; then
	[[ "$(sha256sum < "$ROOT/build/src/drivers/thermal/mediatek/lvts_thermal.c" | cut -d' ' -f1)" == "$LVTS_SHA" ]] \
		|| refuse "lvts_thermal.c is not the audited MT6873 delta"
	grep -q 'compatible = "mediatek,mt6873-lvts-ap";' <<<"$LVTS_AP_NODE" || refuse "LVTS AP node is not mt6873"
	grep -q 'compatible = "mediatek,mt6873-lvts-mcu";' <<<"$LVTS_MCU_NODE" || refuse "LVTS MCU node is not mt6873"
fi
for n in "$LVTS_AP_NODE" "$LVTS_MCU_NODE"; do
	grep -q 'status = "okay";' <<<"$n" && ! grep -qE '^CONFIG_MTK_LVTS_THERMAL=m' "$KCONF" \
		&& refuse "LVTS node enabled without the audited module"
done
# Touch: the Goodix Berlin I2C driver only as a module, pinned; the
# touchscreen only on i2c0 0x5d with the stock pins and the vtp supply.
grep -qE '^CONFIG_TOUCHSCREEN_GOODIX_BERLIN_I2C=y' "$KCONF" && refuse "Goodix Berlin I2C built in (module only)"
if grep -qE '^CONFIG_TOUCHSCREEN_GOODIX_BERLIN_I2C=m' "$KCONF"; then
	[[ "$(sha256sum < "$ROOT/build/src/drivers/input/touchscreen/goodix_berlin_i2c.c" | cut -d' ' -f1)" == "$GOODIX_I2C_SHA" ]] \
		|| refuse "goodix_berlin_i2c.c is not the audited source"
	[[ "$(sha256sum < "$ROOT/build/src/drivers/input/touchscreen/goodix_berlin_core.c" | cut -d' ' -f1)" == "$GOODIX_CORE_SHA" ]] \
		|| refuse "goodix_berlin_core.c is not unmodified mainline"
	# vtp (MT6360 LDO2, touch AVDD) exactly the stock 2.6 V, nothing else
	VTP_NODE="$(awk '/^\t\t\t\t\tldo2 \{$/{f=1} f{print} f&&/^\t\t\t\t\t};$/{exit}' <<<"$DTS_TEXT")"
	[[ "$(grep -oP '^\t\t\t\t\t\t\K.*;$' <<<"$VTP_NODE" | grep -v '^phandle = ' | tr '\n' '|')" == 'regulator-name = "vtp";|regulator-min-microvolt = <0x27ac40>;|regulator-max-microvolt = <0x27ac40>;|' ]] \
		|| refuse "vtp (MT6360 LDO2) is not fixed at 2.6 V"
fi
# Panel rule (AGENTS.md rule 3), Display Stage 3: mediatek-drm and the
# SH8802B panel only as modules (blacklisted on the rootfs), and the panel
# driver pinned to the audited source (stock tables only; any change
# re-opens the check in docs/display-stock.md).
grep -qE '^CONFIG_DRM_MEDIATEK=y' "$KCONF" && refuse "DRM_MEDIATEK built in (module only)"
if grep -qE '^CONFIG_DRM_MEDIATEK=m' "$KCONF"; then
	grep -qE '^CONFIG_DRM_PANEL_SHENGHE_SH8802B=m$' "$KCONF" || refuse "SH8802B panel not a module"
	[[ "$(sha256sum < "$ROOT/build/src/drivers/gpu/drm/panel/panel-shenghe-sh8802b.c" | cut -d' ' -f1)" == "$PANEL_SHA" ]] \
		|| refuse "panel-shenghe-sh8802b.c is not the audited source"
fi
# Video V1 (docs/video-stock.md): SCP + decoder only as modules; the SCP
# with the ChromeOS MT8192 firmware and its pool exactly at 0x50000000
# (the firmware's DRAM segment), clear of every LK mblock; mtk_scp pinned
# (unmodified v6.18.58); no IOMMU/SMI/larb node enabled (the modules exist
# only for Kconfig) and the encoder (VENC domain not described) off.
grep -qE '^CONFIG_MTK_SCP=y' "$KCONF" && refuse "MTK_SCP built in (module only)"
grep -qE '^CONFIG_VIDEO_MEDIATEK_VCODEC=y' "$KCONF" && refuse "VIDEO_MEDIATEK_VCODEC built in (module only)"
grep -qE '^CONFIG_MTK_IOMMU=y' "$KCONF" && refuse "MTK_IOMMU built in"
grep -qE '^CONFIG_MTK_SMI=y' "$KCONF" && refuse "MTK_SMI built in"
SCP_NODE="$(awk '/^\t\tscp@10500000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
if grep -q 'status = "okay";' <<<"$SCP_NODE"; then
	grep -qE '^CONFIG_MTK_SCP=m$' "$KCONF" || refuse "SCP node without the SCP module"
	[[ "$(sha256sum < "$ROOT/build/src/drivers/remoteproc/mtk_scp.c" | cut -d' ' -f1)" == "$SCP_SHA" ]] \
		|| refuse "mtk_scp.c is not the audited source"
	grep -q 'firmware-name = "mediatek/mt8192/scp.img";' <<<"$SCP_NODE" || refuse "SCP firmware is not mediatek/mt8192/scp.img"
	grep -qE 'pinctrl|cros-ec' <<<"$SCP_NODE" && refuse "SCP node has pinctrl or a cros-ec child"
	SCP_MEM_PH="$(grep -oP 'memory-region = <\K[^>]+' <<<"$SCP_NODE")"
	SCP_MEM="$(awk -v ph="phandle = <$SCP_MEM_PH>;" '/^\t\t[a-z][^ ]* \{$/{buf=""; f=1} f{buf=buf $0 "\n"} f&&/^\t\t};$/{if (index(buf, ph)) {printf "%s", buf; exit} f=0}' <<<"$DTS_TEXT")"
	grep -q 'reg = <0x00 0x50000000 0x00 0x2900000>;' <<<"$SCP_MEM" && grep -q 'no-map;' <<<"$SCP_MEM" \
		&& grep -q 'compatible = "shared-dma-pool";' <<<"$SCP_MEM" \
		|| refuse "SCP memory-region is not the 0x50000000 +0x2900000 no-map pool"
fi
VDEC_NODE="$(awk '/^\t\tvideo-codec@16000000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
if grep -q 'status = "okay";' <<<"$VDEC_NODE"; then
	grep -qE '^CONFIG_VIDEO_MEDIATEK_VCODEC=m$' "$KCONF" || refuse "decoder node without the vcodec module"
	grep -q 'status = "okay";' <<<"$SCP_NODE" || refuse "decoder enabled without the SCP"
	# Video I1 (docs/video-chromebook.md): decoder behind the M4U.
	grep -q 'iommus = ' <<<"$VDEC_NODE" || refuse "decoder without iommus (I1: M4U required)"
fi
# Video I1 + display DI1: M4U + SMI common + exactly larb0/1 (display)
# and larb4/5 (decoder), only as modules with the audited (unmodified
# v6.18.58) mtk_iommu.c / mtk-smi.c; enabled M4U users exactly the decoder
# and the display path OVL0, OVL_2L0, RDMA0.
M4U_NODE="$(awk '/^\t\tm4u@1401d000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
SMI_NODE="$(awk '/^\t\tsmi@14002000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT")"
LARBS_ON="$(awk '/^\t\tlarb@[0-9a-f]+ \{$/{f=1; n=$1} f&&/status = "okay";/{print n} f&&/^\t\t};$/{f=0}' <<<"$DTS_TEXT" | sort | tr '\n' ' ')"
if grep -q 'status = "okay";' <<<"$M4U_NODE"; then
	grep -qE '^CONFIG_MTK_IOMMU=m$' "$KCONF" && grep -qE '^CONFIG_MTK_SMI=m$' "$KCONF" \
		|| refuse "M4U enabled without MTK_IOMMU/MTK_SMI as modules"
	[[ "$(sha256sum < "$ROOT/build/src/drivers/iommu/mtk_iommu.c" | cut -d' ' -f1)" == "$IOMMU_SHA" ]] \
		&& [[ "$(sha256sum < "$ROOT/build/src/drivers/memory/mtk-smi.c" | cut -d' ' -f1)" == "$SMI_SHA" ]] \
		|| refuse "mtk_iommu.c / mtk-smi.c is not the audited source"
	grep -q 'status = "okay";' <<<"$SMI_NODE" || refuse "M4U without SMI common"
	[[ "$LARBS_ON" == "larb@14003000 larb@14004000 larb@1600d000 larb@1602e000 " ]] \
		|| refuse "enabled larbs are not exactly larb0/1/4/5: $LARBS_ON"
	IOMMU_USERS="$(awk '/^\t\t[a-z][^ ]*@[0-9a-f]+ \{$/{f=1; n=$1; ok=1; io=0} f&&/^\t\t\t?status = "disabled";/{ok=0} f&&/iommus = /{io=1} f&&/^\t\t};$/{if (ok && io) print n; f=0}' <<<"$DTS_TEXT" | sort | tr '\n' ' ')"
	[[ "$IOMMU_USERS" == "ovl@14005000 ovl@14006000 rdma@14007000 video-codec@16000000 " ]] \
		|| refuse "enabled M4U users are not exactly the decoder + OVL0/OVL_2L0/RDMA0: $IOMMU_USERS"
else
	grep -q 'status = "okay";' <<<"$SMI_NODE" && refuse "SMI common enabled without the M4U"
	[[ -z "$LARBS_ON" ]] || refuse "SMI larb enabled without the M4U: $LARBS_ON"
fi
awk '/^\t\tvcodec@17020000 \{$/{f=1} f{print} f&&/^\t\t};$/{exit}' <<<"$DTS_TEXT" | grep -q 'status = "okay";' \
	&& refuse "video encoder enabled (VENC not audited)"
# LK applies the dtbo overlay: the base DTB needs __symbols__.
grep -q '__symbols__' <<<"$DTS_TEXT" || refuse "DTB built without -@ (LK overlay would fail)"

RD="$(mktemp -d)"
trap 'rm -rf "$RD"' EXIT
mkdir -p "$RD"/{bin,dev,proc,sys,tmp}
cp "$BUSYBOX" "$RD/bin/busybox"
cp "$ROOT/initramfs/init" "$RD/init"
cp "$ROOT/initramfs/astro-disp" "$RD/bin/astro-disp"
cp "$ROOT/initramfs/astro-console" "$RD/bin/astro-console"
chmod 755 "$RD/init" "$RD/bin/busybox" "$RD/bin/astro-disp" "$RD/bin/astro-console"
( cd "$RD" && find . | LC_ALL=C sort | cpio -o -H newc --owner=0:0 --quiet ) \
	| gzip -9n > "$OUT/initramfs.cpio.gz"

python3 -I "$ROOT/bin/mkbootimg.py" --kernel "$OUT/Image.gz" \
	--ramdisk "$OUT/initramfs.cpio.gz" --dtb "$BOOT_DTB" --cmdline "$CMDLINE" \
	-o "$OUT/$OUTNAME"
SIZE=$(stat -c %s "$OUT/$OUTNAME")
(( SIZE <= BOOT_PART_SIZE )) || { echo "$OUTNAME is $SIZE bytes, boot_a holds $BOOT_PART_SIZE" >&2; exit 1; }

# AVB hash footer (try1 finding, docs/session-log.md 2026-11-25): on this
# LK, AVB is what loads boot_a. Without a footer libavb stops at "invalid
# vbmeta header", never loads the image, and LK asserts at
# boot_info.c:554 (g_boot_info.hdr_loaded). vbmeta_a chains "boot" to
# Planet's key; unlocked (orange) LK tolerates a rejected key or a wrong
# digest but not missing metadata. So: a well-formed footer as stock
# (SHA256_RSA2048, partition "boot", rollback index 0), signed with a
# local dev key. The footer also pads the image to the full partition.
AVBKEY="$ROOT/build/avb/astro-dev-rsa2048.pem"
if [[ ! -f "$AVBKEY" ]]; then
	mkdir -p "$(dirname "$AVBKEY")"
	openssl genrsa -out "$AVBKEY" 2048 2>/dev/null
fi
avbtool add_hash_footer --image "$OUT/$OUTNAME" --partition_name boot \
	--partition_size "$BOOT_PART_SIZE" --algorithm SHA256_RSA2048 \
	--key "$AVBKEY" --rollback_index 0
avbtool info_image --image "$OUT/$OUTNAME" | grep -qE "Partition Name: +boot" \
	|| { echo "AVB footer missing after add_hash_footer" >&2; exit 1; }

echo "busybox: $("$BUSYBOX" | head -1)"
echo "cmdline: $CMDLINE"
echo "$OUTNAME: $SIZE bytes used, AVB footer, padded to $(stat -c %s "$OUT/$OUTNAME")"
sha256sum "$OUT/initramfs.cpio.gz" "$OUT/$OUTNAME"
