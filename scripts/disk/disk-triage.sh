

#/var full

df -h /var

du -sht 1G /var/log/*

truncate -s 100m /var/log/mail*

truncate -s 100m /var/log/cgroup*

truncate -s 100m /var/log/journal*

truncate -s 1m /var/log/syslog*
