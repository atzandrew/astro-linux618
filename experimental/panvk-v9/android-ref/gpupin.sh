#!/system/bin/sh
# gpupin.sh KHZ: fix the MTK GPU OPP (0 = back to DVFS)
echo "$1" > /proc/gpufreq/gpufreq_opp_freq; echo "write rc=$?"
head -2 /proc/gpufreq/gpufreq_opp_freq
sed -n "1p" /proc/gpufreq/gpufreq_var_dump
