import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// https://vite.dev/config/
export default defineConfig({
  plugins: [react()],
  build: {
    // supabase-js + Chart.js + React ≈ 190 kB gzip; masih wajar untuk satu halaman.
    chunkSizeWarningLimit: 700,
  },
})
