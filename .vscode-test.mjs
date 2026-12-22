import { defineConfig } from '@vscode/test-cli';

// End-to-end tests inside a real VS Code: the extension host.
export default defineConfig({
  files: 'out-end-to-end/**/*.end-to-end.js',
  version: 'stable',
  mocha: {
    ui: 'bdd',
    timeout: 20000,
  },
});
