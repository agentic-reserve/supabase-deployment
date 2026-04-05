# Supabase Self-Hosting with Security Hardening

Complete deployment configuration for self-hosted Supabase with rust-libcrux security enhancements.

## Overview

| Component | Technology | Security Layer |
|-----------|------------|----------------|
| Database | PostgreSQL 15 | libcrux TLS encryption |
| Auth | GoTrue | Post-quantum crypto |
| API | PostgREST | JWT validation hardened |
| Storage | Storage API | AES-256-GCM encryption |
| Realtime | Elixir | Secure WebSocket |
| Kong | API Gateway | mTLS with libcrux |

## Directory Structure

```
supabase-deployment/
├── docker/                        # Docker Compose setup
│   ├── docker-compose.yml         # Main compose file
│   ├── docker-compose.override.yml # Local overrides
│   ├── .env.example              # Environment template
│   └── volumes/                   # Persistent data
│
├── kubernetes/                    # K8s Helm charts
│   ├── Chart.yaml
│   ├── values.yaml
│   ├── values-production.yaml
│   └── templates/
│
├── security/                      # Security hardening
│   ├── libcrux-config/           # PQ crypto settings
│   ├── tls/                      # Certificate management
│   └── policies/                 # RLS & access policies
│
└── scripts/                       # Deployment helpers
    ├── init.sh                   # Initialization
    ├── backup.sh                 # Backup routine
    └── migrate.sh                # Migration tool
```

## Quick Start

### Docker (Development)

```bash
cd docker
cp .env.example .env
# Edit .env with your secrets
docker-compose up -d
```

### Kubernetes (Production)

```bash
cd kubernetes
helm dependency update
helm install argus-supabase . -f values-production.yaml
```

## Security Hardening

### rust-libcrux Integration

rust-libcrux provides post-quantum cryptographic primitives:

- **ML-KEM**: Key encapsulation mechanism
- **ML-DSA**: Digital signatures
- **AES-256-GCM**: Symmetric encryption
- **X25519**: Key exchange

### Configuration

1. **Database Encryption**: Enable at-rest encryption
2. **TLS 1.3**: Mandatory with PQ key exchange
3. **JWT Signing**: Use ML-DSA for token signatures
4. **Storage**: Client-side encryption with AES-256-GCM

## Environment Setup

Required environment variables:

```bash
# Database
POSTGRES_PASSWORD=your_secure_password
POSTGRES_DB=postgres
DATABASE_URL=postgresql://postgres:${POSTGRES_PASSWORD}@db:5432/postgres

# Auth
JWT_SECRET=your_jwt_secret_key
ANON_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...
SERVICE_ROLE_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...

# Security (libcrux)
LIBCRUX_PQ_ENABLED=true
LIBCRUX_TLS_VERSION=1.3
LIBCRUX_CIPHER_SUITES=AES256-GCM-SHA384

# Storage
STORAGE_S3_BUCKET=your-bucket
STORAGE_S3_ENDPOINT=https://s3.amazonaws.com
```

## Monitoring

- Health checks at `/health`
- Metrics at `/metrics` (Prometheus)
- Logs via vector to Loki
- Tracing via OpenTelemetry

## Backup & Recovery

```bash
# Automated backup
./scripts/backup.sh full

# Point-in-time recovery
./scripts/backup.sh restore --timestamp 2026-04-05T00:00:00Z
```

## License

MIT License - See LICENSE file
