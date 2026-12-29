{ ... }: {
  perSystem = { pkgs, config, ... }: {
    devShells.piquel = pkgs.mkShell {
      inputsFrom = [ config.packages.piquel ];
      packages = with pkgs; [
        cargo
        rustc
        rustfmt
        clippy
        rust-analyzer
        fzf
        cargo-deny
        just
        git
        tmux
      ];
    };
  };
}
