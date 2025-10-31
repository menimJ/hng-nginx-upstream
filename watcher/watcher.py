import os
import time
import re
import requests
import collections
from datetime import datetime
import io


# === Environment Variables ===
LOG_FILE = "/var/custom_logs/access.log"
SLACK_WEBHOOK = os.getenv("SLACK_WEBHOOK_URL")
ERROR_RATE_THRESHOLD = float(os.getenv("ERROR_RATE_THRESHOLD", 2.0))
WINDOW_SIZE = int(os.getenv("WINDOW_SIZE", 200))
ALERT_COOLDOWN_SEC = int(os.getenv("ALERT_COOLDOWN_SEC", 300))
MAINTENANCE_MODE = os.getenv("MAINTENANCE_MODE", "false").lower() == "true"

# === Internal State ===
recent_statuses = collections.deque(maxlen=WINDOW_SIZE)
last_alert_time = 0
last_pool = None

# === Slack Post Helper ===
def post_slack(message, emoji=":rotating_light:"):
    """Send alert message to Slack webhook"""
    if not SLACK_WEBHOOK:
        print("[WARN] SLACK_WEBHOOK_URL not set. Printing message only.")
        print(message)
        return
    payload = {"text": f"{emoji} {message}"}
    try:
        res = requests.post(SLACK_WEBHOOK, json=payload, timeout=3)
        res.raise_for_status()
    except Exception as e:
        print(f"[ERROR] Failed to send Slack alert: {e}")

# === Log Tail Helper ===

def follow(file_path):
    while not os.path.exists(file_path):
        print(f"[WAIT] Waiting for {file_path}...")
        time.sleep(1)
    with open(file_path, "r") as f:
        try:
            f.seek(0, os.SEEK_END)
        except io.UnsupportedOperation:
            print("[WARN] Log stream not seekable; starting from beginning.")
        while True:
            line = f.readline()
            if not line:
                time.sleep(0.5)
                continue
            yield line

# === Alert Logic ===
def process_line(line):
    """Parse one Nginx log line for pool, status, and detect anomalies"""
    global last_pool, last_alert_time

    # Example line contains: pool=blue release=blue-r1 upstream_status=200 ...
    match = re.search(r"pool=(\w+).*upstream_status=(\d+)", line)
    if not match:
        return

    pool, status_code = match.groups()
    status_code = int(status_code)
    recent_statuses.append(status_code)

    # Skip if maintenance mode is enabled
    if MAINTENANCE_MODE:
        return

    # --- Failover Detection ---
    if last_pool and pool != last_pool:
        msg = f"⚠️ *Failover detected:* `{last_pool}` → `{pool}` at {datetime.utcnow().isoformat()}Z"
        print(msg)
        post_slack(msg, emoji=":warning:")
    last_pool = pool

    # --- Error Rate Detection ---
    errors = sum(1 for s in recent_statuses if s >= 500)
    total = len(recent_statuses)
    error_rate = (errors / total) * 100 if total > 0 else 0

    now = time.time()
    if error_rate > ERROR_RATE_THRESHOLD and now - last_alert_time > ALERT_COOLDOWN_SEC:
        msg = (
            f"🚨 *High error rate detected!* {error_rate:.2f}% 5xx responses "
            f"over the last {total} requests (threshold: {ERROR_RATE_THRESHOLD}%)"
        )
        print(msg)
        post_slack(msg)
        last_alert_time = now

# === Main Loop ===
def main():
    print(f"[INFO] Starting Nginx Log Watcher")
    print(f"[INFO] Monitoring {LOG_FILE}")
    print(f"[INFO] Threshold: {ERROR_RATE_THRESHOLD}% | Window: {WINDOW_SIZE} | Cooldown: {ALERT_COOLDOWN_SEC}s")

    for line in follow(LOG_FILE):
        process_line(line)

if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("\n[INFO] Shutting down watcher.")
