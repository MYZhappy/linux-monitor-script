#!/bin/bash

# ---------- 配置 ----------
WARN_THRESHOLD=80
CRIT_THRESHOLD=90
ALERT_SILENCE=300
ALERT_STATE_DIR="/tmp/monitor_alerts"
EMAIL_TO="1906108914@qq.com"
LOG_FILE="/home/mmy/system_monitor.log"   
mkdir -p "$ALERT_STATE_DIR"

# ---------- 告警函数 ----------
send_alert() {
    local level=$1
    local metric=$2
    local current_value=$3
    local message="$metric 使用率异常：当前值 $current_value，阈值 $level"

    local state_file="$ALERT_STATE_DIR/${metric}_${level}"
    local now=$(date +%s)

    if [ -f "$state_file" ]; then
        last_time=$(cat "$state_file")
        if [ $((now - last_time)) -lt $ALERT_SILENCE ]; then
            return
        fi
    fi

    echo "$message" | mail -s "[$level] $metric 告警" "$EMAIL_TO"
    echo "$now" > "$state_file"
}

# ---------- 表头（每次运行只写一次）----------
if [ ! -f "$LOG_FILE" ]; then
    printf "Memory\tDisk\tCPU\tTCP\tINODE\n" > "$LOG_FILE"
else
    printf "Memory\tDisk\tCPU\tTCP\tINODE\n" >> "$LOG_FILE"
fi

# ---------- 主循环 ----------
end=$((SECONDS + 3600))
while [ $SECONDS -lt $end ]; do
    MEMORY=$(free -m | awk 'NR==2{printf "%.2f%%", $3*100/$2}')
    DISK=$(df -h | awk '$NF=="/"{print $5}')
    CPU=$(uptime | awk -F'load average:' '{print $2}' | cut -d, -f1 | xargs)      # 平均负载，不加%
    TCP_ESTAB=$(ss -t state established | grep -c '^tcp')
    INODE=$(df -i | awk '$NF=="/"{print $5}')

    printf "%s\t%s\t%s\t%s\t%s\n" "$MEMORY" "$DISK" "$CPU" "$TCP_ESTAB" "$INODE" | tee -a "$LOG_FILE"

    mem_int=${MEMORY%.*}
    if [ "$mem_int" -ge $CRIT_THRESHOLD ] 2>/dev/null; then
        send_alert "CRITICAL" "Memory" "$MEMORY"
    elif [ "$mem_int" -ge $WARN_THRESHOLD ] 2>/dev/null; then
        send_alert "WARN" "Memory" "$MEMORY"
    fi

    disk_int=${DISK%\%}
    if [ "$disk_int" -ge $CRIT_THRESHOLD ] 2>/dev/null; then
        send_alert "CRITICAL" "Disk" "$DISK"
    elif [ "$disk_int" -ge $WARN_THRESHOLD ] 2>/dev/null; then
        send_alert "WARN" "Disk" "$DISK"
    fi

    inode_int=${INODE%\%}
    if [ "$inode_int" -ge $CRIT_THRESHOLD ] 2>/dev/null; then
        send_alert "CRITICAL" "Inode" "$INODE"
    elif [ "$inode_int" -ge $WARN_THRESHOLD ] 2>/dev/null; then
        send_alert "WARN" "Inode" "$INODE"
    fi

    if [ "$TCP_ESTAB" -gt 1000 ] 2>/dev/null; then
        send_alert "WARN" "TCP_ESTAB" "$TCP_ESTAB"
    fi

    sleep 5
done
