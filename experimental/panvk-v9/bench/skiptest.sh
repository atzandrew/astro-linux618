#!/bin/bash
# skiptest.sh A-B: replay the capture on PanVK with PANVK_SKIP_DRAWS=A-B,
# screenshot frame 182 into /var/tmp/skiptest/A-B.png. Headless. Runs on the Astro.
R=$1; mkdir -p /var/tmp/skiptest; cd /var/tmp/skiptest; rm -rf tmp-$R; mkdir tmp-$R
export PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 PANVK_NO_HOST_IMAGE_COPY=1 PANVK_SKIP_DRAWS=$R
export VK_ICD_FILENAMES=/var/tmp/panvk-v9/share/vulkan/icd.d/panfrost_icd.aarch64.json
timeout 600 /var/tmp/gfxr/bin/gfxrecon-replay --opcd --remove-unsupported --swapchain offscreen \
    --screenshots 182 --screenshot-format png --screenshot-dir /var/tmp/skiptest/tmp-$R \
    /var/tmp/gfxr-cap/heaven.gfxr >/dev/null 2>&1
mv tmp-$R/*182*.png $R.png 2>/dev/null; rm -rf tmp-$R
ls $R.png
