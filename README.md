# Blue/Green with Nginx (Auto-failover + Manual Toggle)

## Run
```bash
cp .env.example .env
# fill in BLUE_IMAGE and GREEN_IMAGE, adjust ACTIVE_POOL/RELEASE_ID_* if you like
docker compose up -d
