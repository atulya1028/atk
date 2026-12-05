import tailwindcss from '@tailwindcss/vite';
import { sveltekit } from '@sveltejs/kit/vite';
import { fileURLToPath } from 'node:url';
import { defineConfig, searchForWorkspaceRoot } from 'vite';

export default defineConfig({
    plugins: [tailwindcss(), sveltekit()],
    server: {
        port: 8080,
        host: true,
        fs: {
            allow: [
                searchForWorkspaceRoot(process.cwd()),
                fileURLToPath(new URL('../app/assets/lottie', import.meta.url))
            ]
        }
    }
});
