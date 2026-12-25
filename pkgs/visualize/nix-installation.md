## Nix installation

Nix manages this skill. These rules override the rest of this file and its references.

- The skill folder is read-only, and its dependencies are installed. Do not run `npm install`, `pnpm install`, or `git pull` in it.
- Run the scripts from the root of the user's project. Without `--dir`, `new-studio.mjs` creates the lesson in `.artifacts/visualize/<slug>/`.
- Use the paths that the scaffolder prints. The built page is `<folder>/dist/<slug>.html`, not `dist/<slug>.html`. Give an output path outside the skill folder to every other script that writes a file.
- Build silent lessons with captions. The voice packages are not installed, so do not run `studio-voice.mjs`, and pass `--no-voice` to the build.
- Do not publish lessons. The publish command is disabled.
