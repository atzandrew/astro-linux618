#!/system/bin/sh
# gpusample.sh N INTERVAL: N samples of GPU clock (kHz) and load (%) from MTK gpufreq.
n=${1:-100}; dt=${2:-0.25}; i=0
while [ $i -lt $n ]; do
  f=$(sed -n 's/^Freq: [0-9]* (\([0-9]*\)).*/\1/p' /proc/gpufreq/gpufreq_var_dump)
  l=$(sed -n 's/^gpu_loading *: *//p' /proc/gpufreq/gpufreq_var_dump)
  echo "$(date +%s.%N | cut -c1-14) $f $l"
  i=$((i+1)); sleep $dt
done
