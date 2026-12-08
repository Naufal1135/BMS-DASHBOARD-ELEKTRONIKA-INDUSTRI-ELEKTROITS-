# Dashboard BMS

React 19 + TypeScript 7 + Vite 8 + Chart.js 4 + supabase-js 2. Butuh Node.js 20.19+ / 22.12+.

```powershell
npm install
Copy-Item .env.example .env.local   # isi URL & publishable key
npm run dev                         # http://localhost:5173
npm test                            # unit test logika status/riwayat
npm run uji-akses                   # uji akses lewat Data API (butuh uji-akses.local.env)
npm run build                       # hasil di dist/
```

Langkah lengkap dan kriteria uji: `../docs/TAHAP1_SUPABASE_DASHBOARD.md`.

| Folder/file | Isi |
| --- | --- |
| `src/lib/supabase.ts` | Klien Supabase + validasi variabel lingkungan |
| `src/lib/status.ts` | Interval polling, status umur data, penggabungan riwayat, celah grafik |
| `src/hooks/useTelemetry.ts` | Polling 10 s / 30 s, batas waktu request, pembatalan saat logout |
| `src/components/` | Login, Dashboard (daftar perangkat), TelemetryPanel, StatusBar, MetricCard, HistoryChart |
