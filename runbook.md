# 🧭 Runbook — Blue/Green Failover Alerts

## Alert Types

### ⚠️ Failover Detected
- **Meaning:** Nginx switched traffic between Blue and Green.
- **Triggered by:** `X-App-Pool` change in logs.
- **Action:**  
  1. Check if `/chaos/start` was triggered intentionally.  
  2. Run `curl -i http://localhost:8080/version` to confirm the active pool.  
  3. Inspect app logs to verify Blue or Green is healthy.

### 🚨 High Error Rate
- **Meaning:** More than 2% of recent requests returned HTTP 5xx errors.
- **Action:**  
  1. Check `/var/log/nginx/access.log` for patterns.  
  2. Inspect upstream containers (`docker compose logs app_blue` / `app_green`).  
  3. Toggle `ACTIVE_POOL` or restart affected container if needed.

### 🛠 Maintenance Mode
- **Meaning:** Alerts are suppressed (planned downtime).
- **Action:**  
  Set `MAINTENANCE_MODE=true` in `.env` before restarting watcher to pause alerts.

### ✅ Recovery
- **Meaning:** Primary is back online after failover.
- **Action:**  
  Check Nginx health (`/version`) and revert pool manually if desired.

---
