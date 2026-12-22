{
  description = "Compl.ai production server";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/ff8c1669a92f2e940794464130164ea73ed8c9a6";
  inputs.bun2nix.url = "github:nix-community/bun2nix/0f2a1f0b6f42cebe3b149bf62d38754c5e0e9729";
  inputs.bun2nix.inputs.nixpkgs.follows = "nixpkgs";

  outputs =
    { nixpkgs, bun2nix, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      b2n = bun2nix.packages.x86_64-linux.default;
      pname = "compl.ai";
    in
    {
      formatter.x86_64-linux = pkgs.nixfmt-tree;

      packages.x86_64-linux.bun2nix = b2n;
      packages.x86_64-linux.default = pkgs.stdenvNoCC.mkDerivation {
        inherit pname;
        version = "0.0.0";
        passthru.requiresWasiPython = true;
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
          b2n.hook
          pkgs.makeWrapper
        ];
        bunDeps = b2n.fetchBunDeps { bunNix = ./bun.nix; };
        dontRunLifecycleScripts = true;
        bunInstallFlags = [
          "--offline"
          "--frozen-lockfile"
          "--backend=copyfile"
        ];
        buildPhase = ''
          runHook preBuild
          # nf3 rewrites copied manifests. The Nix registry cache is read-only.
          chmod -R u+w node_modules
          # Use content ETags, not the build clock, for static assets.
          substituteInPlace node_modules/nitro/dist/_build/common2.mjs \
            --replace-fail 'mtime: stat$1.mtime.toJSON(),' ""
          bun --bun run build
          runHook postBuild
        '';
        installPhase = ''
          runHook preInstall
          mkdir -p "$out/lib/${pname}"
          mv .output/{public,server} "$out/lib/${pname}/"
          # Keep the caller's working directory for the writable rules/dynamic cache.
          makeWrapper ${pkgs.bun}/bin/bun "$out/bin/${pname}" \
            --set NODE_ENV production \
            --set-default NITRO_HOST 127.0.0.1 \
            --set-default PORT 3000 \
            --add-flags "--no-install --no-env-file $out/lib/${pname}/server/index.mjs"
          runHook postInstall
        '';
        meta.mainProgram = pname;
      };
    };
}
