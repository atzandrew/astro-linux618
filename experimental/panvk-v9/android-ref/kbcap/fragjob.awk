# fragjob.awk: print the first fragment job whose framebuffer is square (shadow cascade),
# with addresses and sample-location rows removed, nested duplicate blocks skipped.
/Type: Fragment/ {buf=""; on=1}
on && /^Job Header/ && buf!="" {if (sq) {print buf; exit} on=0}
on {
  line=$0
  if (line ~ /^ *\(0, 0\),?$/) next
  gsub(/0x[0-9a-f]+/, "ADDR", line); gsub(/@[0-9a-f]+/, "@ADDR", line)
  buf=buf line "\n"
  if ($0 ~ /^  Width: (2048|4096)$/) sq=1
}
END {if (on && sq) print buf}
