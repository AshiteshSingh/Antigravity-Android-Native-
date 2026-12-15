#!/system/bin/sh
echo $$ > /data/local/tmp/agy_watch.pid
sleep 12
while dumpsys activity activities 2>/dev/null | grep -q "com.google.android.apps.antigravity/.MainActivity"; do
  sleep 10
done
sleep 3
if ! dumpsys activity activities 2>/dev/null | grep -q "com.google.android.apps.antigravity/.MainActivity"; then
  [ -f /data/local/tmp/dropbear.pid ] && kill $(cat /data/local/tmp/dropbear.pid) 2>/dev/null
  pkill -f agy_ssh/dropbear 2>/dev/null
  am force-stop com.google.android.apps.antigravity 2>/dev/null
fi
rm -f /data/local/tmp/agy_watch.pid
