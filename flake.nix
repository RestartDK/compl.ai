{
  description = "Compl.ai production server";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/ff8c1669a92f2e940794464130164ea73ed8c9a6";

  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      pname = "compl.ai";
      nodeModules =
        pkgs.runCommand "${pname}-node-modules"
          {
            nativeBuildInputs = [ pkgs.bun ];
            outputHashMode = "recursive";
            outputHash = "sha256-SSEKt/HvvXYDMVfZSTKKuMvHByBdVRa5QGLGHILz8Sg=";
          }
          ''
            export HOME="$TMPDIR"
            cp ${./package.json} package.json
            cp ${./bun.lock} bun.lock
            bun install --frozen-lockfile --ignore-scripts
            mv node_modules "$out"
          '';
    in
    {
      formatter.x86_64-linux = pkgs.nixfmt-tree;

      packages.x86_64-linux.default = pkgs.stdenvNoCC.mkDerivation {
        inherit pname;
        version = "0.0.0";
        src = pkgs.lib.fileset.toSource {
          root = ./.;
          fileset = pkgs.lib.fileset.unions [
            ./package.json
            ./bun.lock
            ./vite.config.ts
            ./tsconfig.json
            ./tsconfig.app.json
            ./tsconfig.node.json
            ./index.html
            ./src
            ./public
            ./server.ts
            ./server/src
          ];
        };
        nativeBuildInputs = [
          pkgs.bun
          pkgs.nodejs
          pkgs.makeWrapper
        ];
        buildPhase = ''
          runHook preBuild
          export HOME="$TMPDIR"
          cp -R ${nodeModules} node_modules
          chmod -R u+w node_modules
          patchShebangs --build node_modules/typescript/bin node_modules/vite/bin
          bun run build
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          mkdir -p "$out/lib"
          mv .output "$out/lib/${pname}"
          # Keep the caller's working directory for the writable rules/dynamic cache.
          makeWrapper ${pkgs.bun}/bin/bun "$out/bin/${pname}" \
            --set NODE_ENV production \
            --set-default NITRO_HOST 127.0.0.1 \
            --set-default PORT 3000 \
            --set-default PYTHON_BIN ${pkgs.python3}/bin/python3 \
            --add-flags "--no-install --no-env-file $out/lib/${pname}/server/index.mjs"
          runHook postInstall
        '';
        meta.mainProgram = pname;
      };
    };
}
