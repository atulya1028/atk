# Novtek ATK

Flutter clinical wellbeing web & mobile app in [app/](app/) backed by the Express + PostgreSQL + Prisma API in [backend/express_server/](backend/express_server/).

## Run Locally (Same Setup as AWS EC2)

Ensure Node.js 22+, PostgreSQL (`127.0.0.1:5432`), Flutter, and Chrome are available, then run from the repository root:

```sh
./run-local.sh
```

What `./run-local.sh` does:
- Ensures `backend/express_server/.env` has `JWT_SECRET`, `DATA_ENCRYPTION_KEY` (AES-256-GCM field encryption), and `DATABASE_URL` configured
- Starts the Express API server (`backend/express_server/server.js`) on `http://localhost:8080` and waits for `/health/ready` (`200`)
- Launches the Flutter app in Chrome connected to `http://localhost:8080`

Useful flags:
- `./run-local.sh --serve`: serves the compiled `app/build/web` bundle directly from Express at `http://localhost:8080` (exact 1:1 mirror of EC2)
- `./run-local.sh --api-only`: runs only Express on `http://localhost:8080`
- `./run-local.sh --mailpit`: intercepts OTP emails locally in Mailpit (`http://127.0.0.1:8025`) instead of sending via SMTP
- `./run-local.sh --restart`: replaces any existing listener on port `8080`
