#!/bin/bash
# android-khr.sh TAG [samples...]: Khronos Vulkan-Samples performance samples on stock
# Android in --benchmark mode (900 frames; FIFO, so ~60 fps), Mali counters (hwcsample)
# over 10 s from 3 s after the benchmark starts. Default sample settings only.
# Results: ~/Build/aref/android/khr-TAG-<sample>.{csv,log}.
set -u
TAG=$1; shift
SAMPLES=${*:-afbc render_passes subpasses pipeline_barriers msaa layout_transitions wait_idle constant_data command_buffer_usage descriptor_management swapchain_images 16bit_arithmetic texture_compression_comparison multi_draw_indirect specialization_constants}
OUT=~/Build/aref/android; mkdir -p $OUT
for s in $SAMPLES; do
  adb shell 'input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard'; sleep 3
  adb shell am force-stop com.khronos.vulkan_samples; adb logcat -c
  adb shell am start -n com.khronos.vulkan_samples/.SampleLauncherActivity \
    --esa cmd "sample,$s,--benchmark,--stop-after-frame,900,--force-close" > /dev/null
  for i in $(seq 60); do adb logcat -d | grep -aqE "Starting Benchmark|Failed when running|Fatal signal" && break; sleep 1; done
  adb shell /data/local/tmp/hwcsample 10 200 3 > $OUT/khr-$TAG-$s.csv 2> /dev/null
  for i in $(seq 40); do adb logcat -d | grep -aqE "Benchmark for .* completed|Failed when running|Fatal signal" && break; sleep 1; done
  adb logcat -d | grep -aE "VulkanSamples|Fatal signal" | grep -aE "Benchmark|error|Fatal|Present mode|extent" > $OUT/khr-$TAG-$s.log
  adb shell am force-stop com.khronos.vulkan_samples
  adb shell input keyevent KEYCODE_SLEEP
  echo "$s: $(grep -aoE "completed in .*|Failed when running.*|Fatal signal.*" $OUT/khr-$TAG-$s.log | head -1)"
  sleep 4
done
