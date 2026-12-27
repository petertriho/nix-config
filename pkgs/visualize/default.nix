{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchPnpmDeps,
  pnpm_11,
  pnpmConfigHook,
  jq,
  yq-go,
  nodejs,
  ungoogled-chromium,
}:
let
  # kokoro-js records narration. It pulls in a native ONNX runtime and
  # downloads an unpinned speech model at run time, so lessons stay silent.
  # The fetcher and the build both run this, so their frozen installs see the
  # same manifest and importer. The tools are referenced by store path because
  # the fetcher PATH holds only its own tools.
  removeVoice = ''
    ${lib.getExe jq} -e '.devDependencies | has("kokoro-js")' package.json > /dev/null
    ${lib.getExe jq} 'del(.devDependencies["kokoro-js"])' package.json > package.json.pruned
    mv package.json.pruned package.json
    ${lib.getExe yq-go} -i 'del(.importers["."].devDependencies["kokoro-js"])' pnpm-lock.yaml
  '';
in
stdenv.mkDerivation (finalAttrs: {
  pname = "visualize";
  version = "5.0.0-unstable-2026-12-26";

  src = fetchFromGitHub {
    owner = "Aaryan1524";
    repo = "Visualize";
    rev = "7acb74bc8aa800a1290f4f4fcf1f7b352c13e29b";
    hash = "sha256-W5OJPlx8ekEF9btDwmK668IXtqa25u7OkqAxnLEkRfc=";
  };

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    postPatch = removeVoice;
    pnpm = pnpm_11;
    fetcherVersion = 5;
    hash = "sha256-/aL3sDQdHFjNeeSVBT5SLxA+mZfjaM1Iyb2uhPnHjsY=";
  };

  nativeBuildInputs = [
    nodejs
    pnpmConfigHook
    pnpm_11
  ];

  # Upstream expects a writable clone. The scaffolder creates lessons in the
  # working directory instead. Lessons import the engine by path, so they go
  # through the link that programs.visualize creates: a store path would stop
  # working after an update and garbage collection.
  #
  # Each patch fails the build when its upstream text changes.
  postPatch =
    removeVoice
    + ''
      substituteInPlace scripts/new-studio.mjs \
        --replace-fail 'const ROOT = realpathSync(resolve(HERE, ".."));' \
          'const LINK = join(homedir(), ".local/share/visualize");
      const ROOT = existsSync(join(LINK, "package.json")) ? LINK : realpathSync(resolve(HERE, ".."));' \
        --replace-fail 'import { fileURLToPath } from "node:url";
      import { startUsage }' 'import { homedir } from "node:os";
      import { fileURLToPath } from "node:url";
      import { startUsage }' \
        --replace-fail 'resolve(dir || projectPath(ROOT, slug, "studio"))' \
          'resolve(dir || join(".artifacts", "visualize", slug))'
    ''
    + lib.optionalString stdenv.hostPlatform.isLinux ''
      substituteInPlace scripts/lib/browser.mjs \
        --replace-fail '"/usr/bin/chromium",' '"${lib.getExe' ungoogled-chromium "chromium"}",'
    ''
    + ''
      # Publishing pushes the lesson to a public fork with the user's GitHub login.
      test -f scripts/publish.mjs
      cp ${./publish-disabled.mjs} scripts/publish.mjs

      substituteInPlace agents/openai.yaml \
        --replace-fail 'allow_implicit_invocation: true' 'allow_implicit_invocation: false'

      for pattern in '^description: ' '^## Visualize a code change$' \
        '^### Publish to the Commons' '^## Core Guardrails'; do
        test "$(grep -c "$pattern" SKILL.md)" = 1 || {
          echo "SKILL.md: expected one line that matches: $pattern" >&2
          exit 1
        }
      done
      awk -v notes=${./nix-installation.md} '
        /^description: / {
          print "description: Build an interactive offline model or a guided visual lesson with Visualize Studio. Use only when the user names Visualize, such as \"/visualize\", \"$visualize\", or \"use Visualize to explain this\". Do not use it for other explainers, diagrams, or code reviews."
          next
        }
        /^## Visualize a code change$/ {
          while ((getline line < notes) > 0) print line
          print ""
        }
        /^### Publish to the Commons/ { skip = 1 }
        /^## Core Guardrails/ { skip = 0 }
        !skip
      ' SKILL.md > SKILL.md.new
      mv SKILL.md.new SKILL.md
      if grep -n 'publish\.mjs' SKILL.md; then
        echo "SKILL.md still refers to publish.mjs" >&2
        exit 1
      fi
    '';

  dontBuild = true;

  # The scripts run in place: the repository is the skill folder.
  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/visualize
    cp -r . $out/share/visualize/

    runHook postInstall
  '';

  # node_modules holds prebuilt esbuild and TypeScript binaries.
  dontStrip = true;

  # Browser checks need Chromium, which does not run reliably in the sandbox.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    skill=$out/share/visualize
    export HOME=$(mktemp -d)
    cd "$(mktemp -d)"

    node $skill/scripts/inspect-lesson.mjs --topic "How does a jet engine work?" > topic.json
    ${lib.getExe jq} -e '[.. | objects | select(has("action"))] | length > 0' topic.json > /dev/null

    node $skill/scripts/new-studio.mjs demo --topic "how an LRU cache evicts" --engine C --mode interactive
    node --test .artifacts/visualize/demo/model.test.mjs
    # The scaffold has no sources yet, and only a preview builds without them.
    node .artifacts/visualize/demo/build.mjs --no-voice --preview
    test -s .artifacts/visualize/demo/dist/demo.html

    if node $skill/scripts/publish.mjs demo 2> publish.err; then
      echo "publish.mjs is not disabled" >&2
      exit 1
    fi
    grep -qF 'Nix manages this skill' publish.err

    if find $skill/node_modules/ -maxdepth 3 \( -name 'kokoro-js*' -o -name 'onnxruntime*' -o -name '@huggingface*' \) | grep .; then
      echo "voice packages found in node_modules" >&2
      exit 1
    fi

    runHook postInstallCheck
  '';

  meta = {
    description = "Agent skill that builds interactive offline models and guided visual lessons";
    homepage = "https://github.com/Aaryan1524/Visualize";
    license = lib.licenses.mit;
    maintainers = [ ];
    platforms = nodejs.meta.platforms;
  };
})
