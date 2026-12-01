import { defineConfig } from 'vite';

console.log('process.env.ELECTRON', process.env.ELECTRON);

// https://vitejs.dev/config/
export default defineConfig({
  base: process.env.ELECTRON === 'true' ? './' : '',
  server: {
    port: 3000,
  }
});
