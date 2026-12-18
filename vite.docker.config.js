// Used only by the "vite" service in compose.dev.yaml. vite.config.js (Herd/production) is unchanged.
import { defineConfig, mergeConfig } from 'vite';
import base from './vite.config.js';

export default mergeConfig(base, defineConfig({
    server: {
        host: '0.0.0.0',
        port: 5174,
        strictPort: true,
        cors: true,
        hmr: { host: 'localhost' },
        watch: { usePolling: true },
    },
}));
