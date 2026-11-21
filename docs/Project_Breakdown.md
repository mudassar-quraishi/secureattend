# SecureAttend — Complete Project Breakdown

> **Multi-signal, anti-proxy attendance verification system for classroom settings (KIET institution)**

---

## 1. What Is This Project?

SecureAttend replaces traditional single-factor QR-code attendance with a **five-layer fusion verification pipeline**. Instead of a student just scanning a QR code (which a friend can screenshot and share), this system simultaneously validates:

1. **QR code** (HMAC-signed, expires every 10s, replay-protected)
2. **Device identity** (SHA-256 fingerprint of the physical phone)
3. **Geolocation** (Haversine distance must be within classroom radius)
4. **Face match + liveness** (InsightFace 512-d embedding cosine similarity + anti-photo heuristics)
5. **Behavioral anomaly** (Isolation Forest ML model per student)

If deterministic layers (1–3) fail → **REJECTED** immediately.  
If soft layers (4–5) fail → **FLAGGED** for faculty manual review.  
All layers pass → **PRESENT**.

---

## 2. Architecture Overview

```mermaid
graph TB
    subgraph "Client Layer"
        FLUTTER["Flutter App<br/>(Android / iOS / Web)"]
    end

    subgraph "API Layer"
        SPRING["Spring Boot 3.3 API<br/>(Kotlin • Port 8080)"]
        WS["WebSocket / STOMP<br/>(QR Rotation + Live Feed)"]
    end

    subgraph "ML Layer"
        FASTAPI["FastAPI ML Service<br/>(Python • Port 8000)"]
        INSIGHT["InsightFace buffalo_s<br/>(ONNX Runtime)"]
        IFOREST["Isolation Forest<br/>(scikit-learn)"]
    end

    subgraph "Data Layer"
        PG["PostgreSQL 15+ (prod)<br/>H2 (dev)"]
    end

    subgraph "Tunnel Layer (optional)"
        CF["Cloudflare Tunnels<br/>(HTTPS for demo)"]
    end

    FLUTTER -->|REST + JWT| SPRING
    FLUTTER -->|STOMP over WS| WS
    SPRING -->|WebClient HTTP| FASTAPI
    FASTAPI --> INSIGHT
    FASTAPI --> IFOREST
    SPRING --> PG
    CF -.->|"trycloudflare.com"| SPRING
    CF -.->|"trycloudflare.com"| FLUTTER
```

| Service | Port | Base URL |
|---------|------|----------|
| Spring Boot Backend | `8080` | `http://localhost:8080/api` |
| FastAPI ML Service | `8000` | `http://localhost:8000` |
| Flutter Client (web) | `3000` | `http://localhost:3000` |
| WebSocket (STOMP) | `8080` | `ws://localhost:8080/ws` |

---

## 3. Technology Stack (Complete)

### 3.1 Backend — Spring Boot (Kotlin)

| Category | Technology | Version | Purpose |
|----------|-----------|---------|---------|
| Framework | Spring Boot | 3.3.4 | REST API + DI + auto-config |
| Language | Kotlin | 1.9.25 | JVM backend language |
| Web | `spring-boot-starter-web` | — | REST endpoints |
| Security | `spring-boot-starter-security` | — | RBAC + JWT auth filter |
| Database | `spring-boot-starter-data-jpa` | — | ORM + repository layer |
| WebSocket | `spring-boot-starter-websocket` | — | STOMP message broker |
| Validation | `spring-boot-starter-validation` | — | Jakarta Bean Validation |
| HTTP Client | `spring-boot-starter-webflux` | — | `WebClient` calls to ML service |
| DB Migration | Flyway Core | — | Schema migrations (prod) |
| JWT | jjwt (io.jsonwebtoken) | 0.12.6 | Token sign/verify (HMAC-SHA) |
| JSON | Jackson Kotlin Module | — | Kotlin data class serialization |
| Password | BCrypt | — | 12-round password hashing |
| DB Driver | PostgreSQL | — | Production database |
| DB Driver | H2 | — | Development in-memory database |
| Test | JUnit 5 + MockK | 1.13.12 | Unit testing |
| Build | Gradle Kotlin DSL | — | Build tool |

### 3.2 ML Service — FastAPI (Python)

| Category | Technology | Version | Purpose |
|----------|-----------|---------|---------|
| Framework | FastAPI | 0.115.0 | Async REST API |
| Server | Uvicorn | 0.30.6 | ASGI server |
| Face AI | InsightFace | 0.7.3 | Face detection + embedding (buffalo_s) |
| ML Runtime | ONNX Runtime | 1.19.2 | Neural network inference (CPU) |
| Anomaly | scikit-learn | 1.5.2 | Isolation Forest anomaly detection |
| NumPy | numpy | 1.26.4 | Vector math + cosine similarity |
| Image | OpenCV (headless) | 4.10.0.84 | Image decode/processing |
| Image | Pillow | 10.4.0 | Image utilities |
| Validation | Pydantic | 2.9.2 | Request/response schemas |
| Upload | python-multipart | 0.0.9 | Multipart file upload support |
| Container | Docker | — | Optional Dockerfile provided |

### 3.3 Client — Flutter (Dart)

| Category | Package | Version | Purpose |
|----------|---------|---------|---------|
| State Mgmt | flutter_riverpod | ^2.5.1 | Provider-based state management |
| Code Gen | riverpod_annotation + riverpod_generator | ^2.3.5 / ^2.4.3 | Riverpod code generation |
| Routing | go_router | ^14.2.7 | Declarative navigation |
| HTTP | dio | ^5.7.0 | REST client + interceptors |
| WebSocket | stomp_dart_client | ^2.0.0 | STOMP over WebSocket |
| QR Scan | mobile_scanner | ^5.2.3 | Camera-based QR scanning |
| QR Display | qr_flutter | ^4.1.0 | QR code rendering (Display Mode) |
| Permissions | permission_handler | ^11.3.1 | Camera + location permissions |
| GPS | geolocator | ^13.0.1 | Device location coordinates |
| Secure Storage | flutter_secure_storage | ^9.2.2 | JWT token persistence |
| Storage | shared_preferences | ^2.3.2 | Local key-value storage |
| Camera | image_picker | ^1.1.2 | Face photo capture |
| Device ID | device_info_plus | ^10.1.0 | Platform device info |
| Crypto | crypto | ^3.0.5 | SHA-256 device fingerprinting |
| UUID | uuid | ^4.5.1 | UUID generation |
| Date | intl | ^0.19.0 | Date/time formatting |
| UI | google_fonts | ^6.2.1 | Custom typography |
| UI | shimmer | ^3.0.0 | Loading skeleton animations |
| UI | flutter_animate | ^4.5.0 | Micro-animations |
| UI | lottie | ^3.1.2 | Vector animations |
| Icons | cupertino_icons | ^1.0.8 | iOS-style icons |

### 3.4 Infrastructure / DevOps

| Tool | Purpose |
|------|---------|
| Cloudflare Tunnels (`cloudflared`) | Public HTTPS access for demo (auto-installs via PowerShell) |
| ADB (`setup-phone-adb.bat`) | Android device debugging over USB |
| Python `http.server` | Static file server for Flutter web build |
| H2 Console (`/h2-console`) | Dev database browser |

---

## 4. Database Schema (JPA Entities)

```mermaid
erDiagram
    USERS {
        UUID id PK
        string email UK
        string username UK
        string password_hash
        string full_name
        enum role "STUDENT|FACULTY|ADMIN"
        enum status "PENDING|ACTIVE|DEACTIVATED"
        string branch
        string section
        string roll_no
        string father_name
        int semester
        timestamp created_at
        timestamp updated_at
    }

    COURSES {
        UUID id PK
        string code UK
        string name
        string branch
        int course_year
        int semester
        UUID faculty_id FK
        string academic_session
        string course_type
        int credits
        boolean is_active
        UUID created_by FK
        timestamp created_at
        timestamp updated_at
    }

    COURSE_ENROLLMENTS {
        UUID student_id PK_FK
        UUID course_id PK_FK
        timestamp enrolled_at
    }

    SESSIONS {
        UUID id PK
        UUID course_id FK
        UUID faculty_id FK
        double geofence_lat
        double geofence_lon
        int geofence_radius_meters
        int qr_rotation_seconds
        enum status "ACTIVE|CLOSED"
        timestamp started_at
        timestamp closed_at
    }

    SCANS {
        UUID id PK
        UUID session_id FK
        UUID student_id FK
        enum final_status "PRESENT|FLAGGED|REJECTED"
        string device_fingerprint
        double location_lat
        double location_lon
        timestamp submitted_at
    }

    SCAN_LAYER_RESULTS {
        UUID id PK
        UUID scan_id FK
        string layer_name
        boolean passed
        double score
        string detail
    }

    FACE_EMBEDDINGS {
        UUID id PK
        UUID student_id FK
        blob embedding "512 x float32 = 2048 bytes"
        timestamp created_at
    }

    DEVICE_REGISTRATIONS {
        UUID id PK
        UUID student_id FK
        string fingerprint_hash
        string device_info
        boolean is_active
        timestamp registered_at
        timestamp deactivated_at
    }

    REVIEW_QUEUE {
        UUID id PK
        UUID scan_id FK
        string flagged_reason
        enum review_decision "APPROVED|REJECTED"
        UUID reviewed_by FK
        string review_notes
        timestamp flagged_at
        timestamp reviewed_at
    }

    USERS ||--o{ COURSE_ENROLLMENTS : "enrolled in"
    COURSES ||--o{ COURSE_ENROLLMENTS : "has students"
    COURSES ||--o| USERS : "assigned faculty"
    USERS ||--o{ SESSIONS : "conducts"
    COURSES ||--o{ SESSIONS : "has sessions"
    SESSIONS ||--o{ SCANS : "records"
    USERS ||--o{ SCANS : "submits"
    SCANS ||--o{ SCAN_LAYER_RESULTS : "audit trail"
    SCANS ||--o| REVIEW_QUEUE : "flagged scan"
    USERS ||--o| FACE_EMBEDDINGS : "biometric"
    USERS ||--o{ DEVICE_REGISTRATIONS : "registered device"
```

---

## 5. Complete API Reference

### 5.1 Spring Boot Backend REST APIs (`/api`)

#### Authentication (`/api/auth`) — **PUBLIC**

| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| `POST` | `/api/auth/register` | ✗ | Create user account (email must be `@kiet.edu`, role: STUDENT/FACULTY) |
| `POST` | `/api/auth/login` | ✗ | Login via email/username → JWT access + refresh tokens |
| `POST` | `/api/auth/refresh` | ✗ | Refresh expired access token using refresh token |
| `GET` | `/api/auth/me` | ✓ | Get current authenticated user profile |

#### Enrollment (`/api/enrollment`) — **STUDENT role**

| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| `POST` | `/api/enrollment/face` | ✓ Student | Upload face image → ML extracts 512-d embedding → stored (image discarded) |
| `POST` | `/api/enrollment/device` | ✓ Student | Register device SHA-256 fingerprint |
| `PUT` | `/api/enrollment/device` | ✓ Student | Replace registered device (deactivates old one) |
| `GET` | `/api/enrollment/status` | ✓ Student | Check face + device enrollment completeness |

#### Sessions (`/api/sessions`) — **FACULTY role**

| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| `POST` | `/api/sessions` | ✓ Faculty | Create attendance session (course + geofence + QR config) |
| `PATCH` | `/api/sessions/{sessionId}/close` | ✓ Faculty | Close session (blocks new scans, stops QR rotation) |
| `GET` | `/api/sessions/{sessionId}` | ✓ Faculty | Get session details + attendance summary |
| `GET` | `/api/sessions` | ✓ Faculty | List faculty's sessions (paginated, filterable by status) |
| `GET` | `/api/sessions/{sessionId}/qr-token` | ✓ Faculty | Get current QR token (REST polling fallback) |
| `GET` | `/api/sessions/{sessionId}/attendance` | ✓ Faculty | List all scans for session (paginated, filterable by status) |

#### Scan / Fusion Pipeline (`/api/scan`) — **STUDENT role**

| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| `POST` | `/api/scan/verify` | ✓ Student | **Core endpoint** — multipart with 5 signals → runs fusion pipeline → PRESENT/FLAGGED/REJECTED |
| `GET` | `/api/scan/my-history` | ✓ Student | Get student's own attendance history with layer details |

#### Faculty Review (`/api/review`) — **FACULTY role**

| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| `GET` | `/api/review/queue` | ✓ Faculty | List FLAGGED scans pending review (paginated, filterable by session) |
| `PATCH` | `/api/review/{scanId}` | ✓ Faculty | Approve or reject a flagged scan (APPROVED→PRESENT, REJECTED→REJECTED) |

#### Admin (`/api/admin`) — **ADMIN role**

| Method | Endpoint | Auth | Description |
|--------|----------|------|-------------|
| **Courses** | | | |
| `POST` | `/api/admin/courses` | ✓ Admin | Create course (code, name, branch, faculty, semester, etc.) |
| `GET` | `/api/admin/courses` | ✓ Faculty/Admin | List courses (filterable by branch, faculty, semester, search) |
| `PUT` | `/api/admin/courses/{courseId}` | ✓ Admin | Update course details |
| `DELETE` | `/api/admin/courses/{courseId}` | ✓ Admin | Delete course (cascades enrollments) |
| **Course Enrollment** | | | |
| `POST` | `/api/admin/courses/{courseId}/enroll` | ✓ Admin | Enroll students into course (branch-enforced) |
| `DELETE` | `/api/admin/courses/{courseId}/enroll/{studentId}` | ✓ Admin | Remove student from course |
| `GET` | `/api/admin/courses/{courseId}/students` | ✓ Admin | List enrolled students |
| `GET` | `/api/admin/courses/{courseId}/enroll-preview` | ✓ Admin | Preview bulk enrollment by branch |
| `POST` | `/api/admin/courses/{courseId}/enroll-branch` | ✓ Admin | Bulk enroll all active students from course's branch |
| **Users** | | | |
| `GET` | `/api/admin/users` | ✓ Admin | List users (filterable by role, status, branch, semester, search) |
| `GET` | `/api/admin/users/{userId}` | ✓ Admin | Get user details + enrollment status |
| `POST` | `/api/admin/users` | ✓ Admin | Create user (admin-created users are immediately ACTIVE) |
| `PUT` | `/api/admin/users/{userId}` | ✓ Admin | Update user profile |
| `PATCH` | `/api/admin/users/{userId}/status` | ✓ Admin | Change user status (PENDING/ACTIVE/DEACTIVATED) |
| `DELETE` | `/api/admin/users/{userId}` | ✓ Admin | Permanently delete user + all related data |
| `PATCH` | `/api/admin/users/{userId}/approve` | ✓ Admin | Approve pending user (set status to ACTIVE) |
| `DELETE` | `/api/admin/users/{userId}/reject` | ✓ Admin | Reject and delete pending user |

**Total backend REST endpoints: 28**

---

### 5.2 WebSocket / STOMP Channels

| Channel | Direction | Description |
|---------|-----------|-------------|
| `ws://host:8080/ws` | Connect | STOMP handshake endpoint (+ SockJS fallback) |
| `/topic/session/{sessionId}/qr` | Server → Client | Rotating QR token payload (every N seconds) |
| `/topic/session/{sessionId}/attendance` | Server → Client | Real-time scan result feed (on each student scan) |

QR payload:
```json
{ "token": "eyJ...", "rotationSeconds": 10, "expiresAt": 1726654230, "sequenceNumber": 42 }
```

Attendance payload:
```json
{ "scanId": "uuid", "studentName": "...", "finalStatus": "PRESENT", "submittedAt": "..." }
```

---

### 5.3 FastAPI ML Service APIs (`/api`)

| Method | Endpoint | Description |
|--------|----------|-------------|
| `POST` | `/api/face/embed` | Upload face image → extract 512-d embedding (used during enrollment) |
| `POST` | `/api/face/verify` | Compare base64 face frame against stored embedding + liveness check |
| `POST` | `/api/anomaly/score` | Score behavioral features with per-student Isolation Forest |
| `GET` | `/health` | Health check + model load status |

**Total ML endpoints: 4**

---

## 6. The Fusion Pipeline — How Attendance Verification Works

```mermaid
flowchart TD
    START["Student scans QR + submits\ndevice fingerprint, GPS, face frame"]
    
    L1["Layer 1: QR Validation\n• HMAC signature verification\n• JWT expiry check\n• Replay protection (nonce+studentId)"]
    L2["Layer 2: Device Match\n• SHA-256 fingerprint comparison\n• Against enrolled device"]
    L3["Layer 3: Geofence\n• Haversine distance formula\n• Must be ≤ radius meters"]
    L4["Layer 4: Face Verification\n• InsightFace cosine similarity (≥0.55)\n• Anti-photo liveness heuristics\n• Pose angle + aspect ratio + face area"]
    L5["Layer 5: Anomaly Scoring\n• Isolation Forest per-student model\n• Features: time, day, location, face similarity\n• Cold start: score=0 for <5 scans"]
    
    REJECTED["❌ REJECTED"]
    FLAGGED["⚠️ FLAGGED\n(→ Faculty Review Queue)"]
    PRESENT["✅ PRESENT"]
    
    START --> L1
    L1 -->|FAIL| REJECTED
    L1 -->|PASS| L2
    L2 -->|FAIL| REJECTED
    L2 -->|PASS| L3
    L3 -->|FAIL| REJECTED
    L3 -->|PASS| L4
    L4 -->|FAIL| FLAGGED
    L4 -->|PASS| L5
    L5 -->|"score > 0.7"| FLAGGED
    L5 -->|"score ≤ 0.7"| PRESENT
```

> [!IMPORTANT]
> **Graceful degradation (NFR-7):** If the ML service is down, face verification and anomaly scoring default to FLAGGED — the system never silently passes or blocks attendance.

---

## 7. User Roles & Flows

### Student Flow
1. **Register** → account created in `PENDING` status → waits for admin approval
2. **Enroll face** → photo uploaded → ML extracts 512-d embedding → stored as bytes (photo discarded for privacy)
3. **Register device** → SHA-256 fingerprint of device hardware
4. **Attend class** → scan QR (from faculty's display) → app auto-submits QR + device hash + GPS + face frame → pipeline processes → result returned instantly
5. **View history** → see past attendance with per-layer breakdown

### Faculty Flow
1. **Register** → admin approves account
2. **Create session** → select course, set geofence center + radius, configure QR rotation interval
3. **Display Mode** → screen shows rotating QR code (via WebSocket) for students to scan
4. **Monitor** → live attendance feed via WebSocket (see who scanned in real-time)
5. **Review** → flagged scans appear in review queue → approve or reject with notes

### Admin Flow
1. **Bootstrapped** → first admin created on app startup from environment variables
2. **Manage courses** → CRUD courses with branch, semester, faculty assignment
3. **Manage users** → approve pending registrations, create/edit/deactivate/delete users
4. **Enroll students** → individual or bulk enrollment by branch into courses

---

## 8. Security Architecture

| Mechanism | Implementation |
|-----------|---------------|
| **Authentication** | JWT (HMAC-SHA) access token (15 min) + refresh token (7 days) |
| **Authorization** | Spring Security RBAC — `STUDENT`, `FACULTY`, `ADMIN` roles |
| **Password Storage** | BCrypt with 12 rounds |
| **QR Token Security** | HMAC-signed JWT with nonce + expiry + replay protection per session |
| **Device Binding** | SHA-256 device fingerprint hash |
| **Biometric Privacy** | Raw face images never stored — only 512-d float32 embedding (2048 bytes) |
| **CSRF** | Disabled (stateless JWT API) |
| **CORS** | Wildcard allowed origins (development config) |
| **Session** | Stateless (`SessionCreationPolicy.STATELESS`) |
| **Email Restriction** | Registration limited to `@kiet.edu` domain |
| **Account Lifecycle** | PENDING → ACTIVE (admin approval required) → optional DEACTIVATED |

---

## 9. Project File Structure

```
SecureAttend/
├── backend/                              Spring Boot (Kotlin)
│   ├── build.gradle.kts                  Gradle build config
│   ├── src/main/kotlin/com/secureattend/
│   │   ├── SecureAttendApplication.kt    App entry point
│   │   ├── auth/
│   │   │   ├── AuthController.kt         Login, register, refresh, /me
│   │   │   ├── JwtService.kt            Token generation + validation
│   │   │   ├── JwtAuthenticationFilter.kt Request filter (extracts JWT)
│   │   │   └── AdminBootstrap.kt         Seeds initial admin account
│   │   ├── admin/
│   │   │   └── AdminController.kt        Course CRUD, user mgmt, enrollment
│   │   ├── enrollment/
│   │   │   └── EnrollmentController.kt   Face + device enrollment
│   │   ├── session/
│   │   │   ├── SessionController.kt      Create/close/list sessions, QR endpoint
│   │   │   └── QrTokenService.kt         HMAC QR generation, rotation, validation
│   │   ├── scan/
│   │   │   ├── ScanController.kt         /verify endpoint + attendance listing
│   │   │   ├── FusionPipeline.kt         5-layer verification orchestrator
│   │   │   └── FusionModels.kt           LayerResult, FusionResult, ScanInput
│   │   ├── review/
│   │   │   └── ReviewController.kt       Flagged scan review queue
│   │   ├── config/
│   │   │   ├── SecurityConfig.kt         Spring Security chain + CORS
│   │   │   ├── WebSocketConfig.kt        STOMP broker config
│   │   │   ├── AppConfig.kt              WebClient + beans
│   │   │   └── SecureAttendProperties.kt Config binding (@ConfigurationProperties)
│   │   └── common/
│   │       ├── entity/                   9 JPA entities (User, Course, Session, Scan, etc.)
│   │       ├── exception/                Custom exceptions + GlobalExceptionHandler
│   │       └── repository/               9 Spring Data JPA repositories
│   └── src/main/resources/
│       └── application.yml               All configuration + env var defaults
│
├── ml-service/                           FastAPI (Python)
│   ├── app/
│   │   ├── main.py                       FastAPI app + lifespan (model loading)
│   │   ├── face/
│   │   │   ├── router.py                 /embed and /verify endpoints
│   │   │   └── service.py                FaceService (InsightFace wrapper)
│   │   ├── anomaly/
│   │   │   ├── router.py                 /score endpoint
│   │   │   └── service.py                AnomalyService (Isolation Forest)
│   │   └── models/
│   │       └── schemas.py                Pydantic request/response models
│   ├── requirements.txt                  Python dependencies
│   ├── Dockerfile                        Container build
│   └── tests/                            ML service tests
│
├── client/                               Flutter (Dart)
│   ├── lib/
│   │   ├── main.dart                     App entry point
│   │   ├── core/
│   │   │   ├── api/api_client.dart       Dio-based REST client (all API methods)
│   │   │   ├── routing/app_router.dart   GoRouter navigation
│   │   │   ├── services/device_fingerprint_service.dart  SHA-256 device hashing
│   │   │   └── theme/app_theme.dart      Material 3 theme
│   │   └── features/
│   │       ├── auth/                     Login + Register screens + auth provider
│   │       ├── enrollment/               Face + device enrollment screen
│   │       ├── scan/                     QR scanning + attendance submission screen
│   │       ├── display_mode/             Faculty QR display (rotating codes)
│   │       ├── session/                  Create session + session dashboard
│   │       ├── review/                   Faculty flagged scan review queue
│   │       └── admin/                    Admin dashboard screen
│   ├── pubspec.yaml                      Flutter dependencies
│   └── android/ ios/ web/                Platform-specific configs
│
├── docs/
│   ├── API_Contract.md                   Full API specification (638 lines)
│   ├── Coding_Standards.md               Development conventions
│   └── Demo_Guide.md                     Demo walkthrough guide
│
├── start-all.bat                         Launch all 3 services
├── start-backend.bat                     Backend only
├── start-ml.bat                          ML service only
├── start-client.bat                      Flutter web client only
├── start-tunnel.bat / start-tunnel.ps1   Cloudflare tunnel for public HTTPS demo
└── setup-phone-adb.bat                   ADB setup for Android testing
```

---

## 10. Configuration & Environment Variables

All backend config lives in [application.yml](file:///c:/Users/mudas/OneDrive/Desktop/SecureAttend/backend/src/main/resources/application.yml):

| Variable | Default | Description |
|----------|---------|-------------|
| `DB_URL` | H2 file-based (PostgreSQL mode) | JDBC connection string |
| `DB_USERNAME` / `DB_PASSWORD` | `sa` / empty | Database credentials |
| `DB_DRIVER` | `org.h2.Driver` | JDBC driver class |
| `JWT_SECRET` | dev default (32+ chars) | HMAC signing key for auth JWTs |
| `QR_HMAC_SECRET` | dev default (32+ chars) | HMAC signing key for QR tokens |
| `JWT_ACCESS_EXPIRY` | `15` | Access token TTL (minutes) |
| `JWT_REFRESH_EXPIRY` | `7` | Refresh token TTL (days) |
| `ML_SERVICE_URL` | `http://localhost:8000` | FastAPI ML service base URL |
| `ML_SERVICE_TIMEOUT` | `5` | ML service call timeout (seconds) |
| `FACE_SIMILARITY_THRESHOLD` | `0.55` | Cosine similarity match threshold |
| `ANOMALY_FLAG_THRESHOLD` | `0.7` | Anomaly score above which → FLAGGED |
| `GEOFENCE_MAX_RADIUS` | `1000` | Max allowed geofence radius (meters) |
| `ADMIN_EMAIL` | `admin@secureattend.com` | Bootstrap admin email |
| `ADMIN_PASSWORD` | `Admin@1234` | Bootstrap admin password |
| `FLYWAY_ENABLED` | `false` | Enable Flyway migrations (for prod) |
| `H2_CONSOLE_ENABLED` | `true` | Enable H2 web console at `/h2-console` |

---

## 11. How to Run

### Local Development (3 terminals)

```bash
# Terminal 1: Backend
cd backend && ./gradlew bootRun           # http://localhost:8080

# Terminal 2: ML Service
cd ml-service && pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8000   # http://localhost:8000

# Terminal 3: Flutter Client
cd client && flutter pub get && flutter run -d chrome   # http://localhost:3000
```

Or use `start-all.bat` to launch everything at once.

### Public Demo (Cloudflare Tunnel)

Run `start-tunnel.ps1` — it will:
1. Install `cloudflared` if needed
2. Open HTTPS tunnel for backend (port 8080)
3. Build Flutter web with baked-in tunnel URLs
4. Serve the build on port 3000
5. Open HTTPS tunnel for frontend
6. Print shareable public URL

---

## 12. Key Design Decisions

| Decision | Rationale |
|----------|-----------|
| **QR token = HMAC-signed JWT** | Prevents forgery; includes session ID + nonce + expiry; enables replay protection |
| **Face embedding stored, not image** | Privacy-first (NFR-2) — 512 floats (2KB) vs megabytes of raw photos |
| **Fusion pipeline short-circuits on hard layers** | QR/device/geofence failures are definitive; no point running ML |
| **ML failures → FLAGGED, not REJECTED** | Graceful degradation (NFR-7); faculty always has final say |
| **Per-student Isolation Forest** | Each student builds their own behavioral profile; cold start returns 0 (neutral) |
| **In-memory QR rotation state** | `ConcurrentHashMap` in `QrTokenService`; restored from DB on restart |
| **STOMP over WebSocket** | Pub/sub messaging for QR broadcast + live attendance feed |
| **Stateless JWT auth** | No server-side sessions; scales horizontally |
| **H2 in PostgreSQL compatibility mode** | Zero-config dev; seamless switch to Postgres in prod |
| **Branch-enforced enrollment** | Students can only be enrolled in courses matching their branch |
| **Admin approval workflow** | New registrations are `PENDING` until admin approves |

---

## 13. Enumerations Reference

| Enum | Values | Where Used |
|------|--------|------------|
| `UserRole` | `STUDENT`, `FACULTY`, `ADMIN` | User entity, JWT claims, security rules |
| `UserStatus` | `PENDING`, `ACTIVE`, `DEACTIVATED` | Account lifecycle |
| `SessionStatus` | `ACTIVE`, `CLOSED` | Session lifecycle |
| `ScanStatus` | `PRESENT`, `FLAGGED`, `REJECTED` | Scan final result |
| `ReviewDecision` | `APPROVED`, `REJECTED` | Faculty review action |
| `LayerName` | `QR_VALIDATION`, `DEVICE_MATCH`, `GEOFENCE`, `FACE_VERIFICATION`, `ANOMALY` | Per-layer audit trail |

---

## 14. Error Handling

All errors follow a consistent JSON structure:
```json
{
  "error": "VALIDATION_ERROR",
  "message": "Human readable message",
  "status": 400,
  "timestamp": "2026-09-18T10:15:30Z",
  "path": "/api/auth/register",
  "details": { "field": "email", "rejected": "bad@value" }
}
```

Custom exceptions defined in [Exceptions.kt](file:///c:/Users/mudas/OneDrive/Desktop/SecureAttend/backend/src/main/kotlin/com/secureattend/common/exception/Exceptions.kt): `ValidationException`, `ResourceNotFoundException`, `ResourceAlreadyExistsException`, `InvalidCredentialsException`, `SessionClosedException`, `AlreadyAttendedException`, `NotEnrolledException`, `MlServiceUnavailableException`, `ForbiddenException`, `AccountDeactivatedException`, `AccountPendingException`.
