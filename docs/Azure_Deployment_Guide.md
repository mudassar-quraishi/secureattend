# SecureAttend — Microsoft Azure Deployment Guide

This guide deploys all four components of SecureAttend completely on **Microsoft Azure** using **Azure for Students** (`$100` credit / 12 months + free service allowances, **no credit card required**).

---

## Option A (Recommended): Azure Container Apps + Azure Postgres + Azure Static Web Apps

Keeps credit burn minimal by combining Azure's free grants with scale-to-zero containers:

| Component | Azure Service | Pricing Tier |
|---|---|---|
| **Flutter Web** | Azure Static Web Apps | Free (`$0/mo`, built-in HTTPS) |
| **PostgreSQL** | Azure Database for PostgreSQL Flexible Server | Burstable `Standard_B1ms`, 32 GB (750 hrs/mo free 12 mo) |
| **ML Service** | Azure Container Apps (internal ingress) | Consumption (180k vCPU-s + 360k GiB-s/mo free grant) |
| **Backend API** | Azure Container Apps (external ingress) | Consumption (scales to zero when idle) |

> **Container images:** Push images to **GitHub Container Registry (`ghcr.io`)** for free instead of Azure Container Registry (`~$5/mo`).

### 1. Generate Secrets Locally

```bash
openssl rand -base64 32   # Use for JWT_SECRET
openssl rand -base64 32   # Use a DIFFERENT value for QR_HMAC_SECRET
openssl rand -base64 32   # Use for ML_INTERNAL_API_KEY
```

### 2. Provision PostgreSQL Flexible Server (Free Tier)

```bash
az login
az group create --name secureattend-rg --location centralindia

az postgres flexible-server create \
  --resource-group secureattend-rg \
  --name secureattend-pg \
  --location centralindia \
  --admin-user secureattend \
  --admin-password "<STRONG_DB_PASSWORD>" \
  --sku-name Standard_B1ms \
  --tier Burstable \
  --storage-size 32 \
  --version 16 \
  --public-access 0.0.0.0

az postgres flexible-server db create \
  --resource-group secureattend-rg \
  --server-name secureattend-pg \
  --database-name secureattend
```

### 3. Build & Push Container Images (GHCR)

Create a GitHub Personal Access Token (classic) with `write:packages` + `read:packages` scopes, log in to GHCR, and push both images:

```bash
echo "<GITHUB_PAT>" | docker login ghcr.io -u <GITHUB_USER> --password-stdin

docker build -t ghcr.io/<GITHUB_USER>/secureattend-ml:latest ./ml-service
docker build -t ghcr.io/<GITHUB_USER>/secureattend-backend:latest ./backend
docker push ghcr.io/<GITHUB_USER>/secureattend-ml:latest
docker push ghcr.io/<GITHUB_USER>/secureattend-backend:latest
```

*(Note: Either set both packages to **Public** under your GitHub Packages settings, or pass `--registry-server ghcr.io --registry-username <GITHUB_USER> --registry-password <GITHUB_PAT>` to `az containerapp create`.)*

### 4. Deploy ML & Backend to Azure Container Apps

```bash
az extension add --name containerapp --upgrade

az containerapp env create \
  --name secureattend-env \
  --resource-group secureattend-rg \
  --location centralindia \
  --logs-destination none

# Internal-only ML service (not exposed to public internet)
az containerapp create \
  --name secureattend-ml \
  --resource-group secureattend-rg \
  --environment secureattend-env \
  --image ghcr.io/<GITHUB_USER>/secureattend-ml:latest \
  --target-port 8000 \
  --ingress internal \
  --cpu 1.0 --memory 2.0Gi \
  --min-replicas 0 --max-replicas 2 \
  --env-vars \
    ML_ENV=production \
    ML_INTERNAL_API_KEY="<ML_INTERNAL_API_KEY>"

# Allow plain HTTP inside the private Container Apps environment so Spring WebClient calls http://secureattend-ml without TLS cert mismatch
az containerapp ingress enable \
  --name secureattend-ml \
  --resource-group secureattend-rg \
  --type internal \
  --transport http \
  --allow-insecure \
  --target-port 8000

# External Backend API
az containerapp create \
  --name secureattend-backend \
  --resource-group secureattend-rg \
  --environment secureattend-env \
  --image ghcr.io/<GITHUB_USER>/secureattend-backend:latest \
  --target-port 8080 \
  --ingress external \
  --cpu 0.5 --memory 1.0Gi \
  --min-replicas 0 --max-replicas 1 \
  --env-vars \
    SPRING_PROFILES_ACTIVE=prod \
    DB_URL="jdbc:postgresql://secureattend-pg.postgres.database.azure.com:5432/secureattend?sslmode=require" \
    DB_USERNAME=secureattend \
    DB_PASSWORD="<STRONG_DB_PASSWORD>" \
    JWT_SECRET="<JWT_SECRET>" \
    QR_HMAC_SECRET="<QR_HMAC_SECRET>" \
    ML_SERVICE_URL="http://secureattend-ml" \
    ML_INTERNAL_API_KEY="<ML_INTERNAL_API_KEY>" \
    ML_SERVICE_TIMEOUT=25 \
    ADMIN_EMAIL="admin@yourdomain.edu" \
    ADMIN_PASSWORD="<STRONG_ADMIN_PASSWORD>" \
    CORS_ALLOWED_ORIGINS="https://placeholder.azurestaticapps.net" \
    ALLOWED_EMAIL_DOMAINS="@kiet.edu"
```

> **Note:** Keep backend `--max-replicas 1` while `QrTokenService` and STOMP simple broker store active session tokens in memory. Set `--min-replicas 1` on demo days to eliminate cold-start delays.

### 5. Deploy Flutter Web to Azure Static Web Apps

1. Get your backend's public FQDN:
   ```bash
   BACKEND_FQDN=$(az containerapp show \
     --name secureattend-backend \
     --resource-group secureattend-rg \
     --query properties.configuration.ingress.fqdn -o tsv)
   ```
2. Build the web bundle with that backend URL (SPA routing fallback is preconfigured in `client/web/staticwebapp.config.json`):
   ```bash
   cd client
   flutter build web --release \
     --dart-define=API_BASE_URL="https://${BACKEND_FQDN}/api" \
     --dart-define=WS_URL="wss://${BACKEND_FQDN}/ws" \
     --dart-define=ALLOWED_EMAIL_DOMAIN=@kiet.edu
   ```
3. Create the Free Azure Static Web App and deploy `client/build/web`:
   ```bash
   az staticwebapp create \
     --name secureattend-web \
     --resource-group secureattend-rg \
     --location eastasia \
     --sku Free

   SWA_TOKEN=$(az staticwebapp secrets list \
     --name secureattend-web \
     --resource-group secureattend-rg \
     --query "properties.apiKey" -o tsv)

   npx --yes @azure/static-web-apps-cli deploy ./build/web \
     --deployment-token "$SWA_TOKEN" \
     --env production
   ```
4. Update `CORS_ALLOWED_ORIGINS` on `secureattend-backend` with your Static Web App URL:
   ```bash
   WEB_HOST=$(az staticwebapp show \
     --name secureattend-web \
     --resource-group secureattend-rg \
     --query defaultHostname -o tsv)

   az containerapp update \
     --name secureattend-backend \
     --resource-group secureattend-rg \
     --set-env-vars "CORS_ALLOWED_ORIGINS=https://${WEB_HOST}"
   ```

---

## Option B: Single Azure Ubuntu VM (Always-On, Zero Cold Starts)

Use this when running frequent classes where scale-to-zero latency is undesirable (uses `$100` credit faster; deallocate the VM from the Azure Portal when idle).

1. Create an Ubuntu 24.04 VM (at least **2 vCPU / 4 GB RAM**, e.g. `Standard_B2ls_v2` or `Standard_B2s`) and open **ports 80 and 443** in the Azure Network Security Group.
2. Assign a DNS name in the VM's Public IP settings (e.g., `secureattend.centralindia.cloudapp.azure.com`).
3. Install Docker & Docker Compose on the VM, clone the repository, and build Flutter Web:
   ```bash
   cd client
   flutter build web --release \
     --dart-define=ALLOWED_EMAIL_DOMAIN=@kiet.edu
   ```
   *(When served via Caddy on the same domain, `API_BASE_URL` and `WS_URL` automatically resolve to `/api` and `wss://<domain>/ws`.)*
4. Copy `.env.example` to `.env`, populate `DOMAIN_NAME`, database password, and secrets, then launch:
   ```bash
   docker compose -f docker-compose.yml -f docker-compose.vm.yml up -d --build
   ```

---

## Android Signed Release APK Build

1. Generate an upload keystore (one-time, keep off git):
   ```bash
   keytool -genkey -v -keystore ~/secureattend-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias secureattend
   ```
2. Create `client/android/key.properties` (gitignored):
   ```properties
   storePassword=<KEYSTORE_PASSWORD>
   keyPassword=<KEY_PASSWORD>
   keyAlias=secureattend
   storeFile=/absolute/path/to/secureattend-release.jks
   ```
3. Build release APK pointing to your HTTPS Azure backend:
   ```bash
   cd client
   flutter build apk --release \
     --dart-define=API_BASE_URL=https://<BACKEND_DOMAIN>/api \
     --dart-define=WS_URL=wss://<BACKEND_DOMAIN>/ws \
     --dart-define=ALLOWED_EMAIL_DOMAIN=@kiet.edu
   ```

---

## Pre-Production Verification Checklist

Run these checks against a staging or production-like environment before student rollout:

1. **Flyway & PostgreSQL**: Verify clean startup on empty PostgreSQL (`FLYWAY_ENABLED=true`, `DDL_AUTO=validate`) — `V1` + `V2` apply cleanly and `FaceEmbedding` / `FacePhoto` / `AnomalyScanFeature` read and write without Hibernate type errors.
2. **Health & Security Probes**:
   - `GET /actuator/health` returns `200`; `/h2-console` returns `404`/`403`.
   - `ml-service` `/health` returns `200` with `model_loaded: true`; calling `/api/face/verify` without `X-Internal-API-Key` returns `401`.
   - Student JWT receives `403` on `GET /api/enrollment/student/{otherId}/face-image`, `GET /api/scan/{scanId}/face-image`, `PUT /api/enrollment/device`, and `/api/admin/**`.
   - Unauthenticated or student STOMP `SUBSCRIBE` to `/topic/session/{id}/qr` is rejected.
3. **End-to-End Flow (HTTPS + WSS + Real Mobile Hardware)**:
   - Register -> Admin approve -> Enroll face + device -> Faculty create session -> Display Mode live QR rotation over `wss://` -> Student scan on physical Android phone (GPS + camera) -> Verify status updates live -> Flagged scan comparison images load in `FaceComparisonDialog` -> Approve/Reject works.
4. **Resilience & Burst Load**:
   - Simulate `50–100` concurrent student scans inside one `10–15s` QR window (`k6` or `Locust`).
   - Stop `ml-service` briefly and confirm scans degrade cleanly to `FLAGGED` rather than `500` errors.
