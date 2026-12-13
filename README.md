# Booking Billiard — praktikum8

Struktur:
- `backend/`  FastAPI + Strawberry GraphQL + SQLAlchemy + SQLAdmin + Midtrans
- `mobile/`   Proyek Flutter (salin isi folder `lib` dari kit ini ke `mobile/lib`)
- `docker-compose.yml`, `.env.example`

Menjalankan (dari folder praktikum8):
1. Salin `.env.example` menjadi `.env`, lalu isi nilainya.
2. `docker compose up -d --build`
3. Buka http://localhost:8000/graphql (GraphiQL) dan http://localhost:8000/admin (Admin Panel).
