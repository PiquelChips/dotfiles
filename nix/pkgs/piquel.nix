{ ... }: {
  perSystem = { pkgs, lib, ... }: {
    packages.piquel =
      let
        manifest = (lib.importTOML ../../cli/Cargo.toml).package;
      in
      pkgs.rustPlatform.buildRustPackage {
        pname = manifest.name;
        version = manifest.version;
        meta.mainProgram = "piquel";
        src = lib.fileset.toSource {
          root = ../../cli;
          fileset = lib.fileset.unions [
            ../../cli/Cargo.toml
            ../../cli/Cargo.lock
            ../../cli/src
            ../../cli/tests
          ];
        };
        cargoLock.lockFile = ../../cli/Cargo.lock;
        nativeBuildInputs = [ pkgs.installShellFiles ];

        postInstall = ''
          installShellCompletion --cmd piquel \
            --bash <($out/bin/piquel completions bash) \
            --fish <($out/bin/piquel completions fish) \
            --zsh <($out/bin/piquel completions zsh)
        '';
      };
  };
}
