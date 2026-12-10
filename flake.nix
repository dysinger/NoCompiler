{
  description = "NoCompiler — typed RISC-V assembly with Lean 4 proofs, and a binary analysis toolkit";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      # x86_64-darwin is absent on purpose: nixpkgs 26.11 dropped support for it.
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      eachSystem = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # lean4 from nixpkgs is 4.35.0, the version lean/lean-toolchain pins, so
      # `lake build` needs no elan and no network (the lakefile has no deps).
      devPackages =
        pkgs: with pkgs; [
          rustc
          cargo
          rustfmt
          clippy
          lean4
          clang
          lld
          bash
          coreutils
          findutils
          gnused
          gnutar
          gzip
          jq
          python3
          curl
          cacert
          hyperfine
          time
        ];
    in
    {
      # `nix fmt` formats flake.nix with the RFC-style formatter.
      formatter = eachSystem (pkgs: pkgs.nixfmt);

      devShells = eachSystem (pkgs: {
        default = pkgs.mkShell {
          packages = devPackages pkgs;
          # Matches ci.yaml's RUSTFLAGS, so a local build fails where CI would.
          RUSTFLAGS = "-D warnings";
          # Keep cargo's cache and target dir inside the already-ignored target/.
          CARGO_HOME = "target/.cargo-home";
          CARGO_TARGET_DIR = "target";
          shellHook = ''
            echo "NoCompiler dev shell"
            echo "  build  cargo build --release && (cd lean && lake build)"
            echo "  check  scripts/ci/local.sh check"
          '';
        };
      });

      # The Lean library is not a build input: the Rust crates invoke `lake` at
      # verify time, so `nocompiler verify` needs a Lean toolchain on PATH.
      packages = eachSystem (pkgs: {
        default = self.packages.${pkgs.stdenv.hostPlatform.system}.nocompiler;

        nocompiler = pkgs.rustPlatform.buildRustPackage {
          pname = "nocompiler";
          version = (pkgs.lib.importTOML ./Cargo.toml).workspace.package.version;

          # Only VCS metadata and build output need excluding; target/ and
          # lean/.lake/ are gitignored, so a Nix build from a git tree never
          # sees them. cleanSource drops .git and editor litter.
          src = pkgs.lib.cleanSource ./.;
          cargoLock.lockFile = ./Cargo.lock;

          # `profile`, not `--release`: buildRustPackage already passes --profile,
          # and picks up Cargo.toml's own [profile.release].
          profile = "release";

          # The test suite needs the fixture corpus from
          # scripts/toolkit/build-fixtures.sh (qemu, aarch64 cross-gcc, Go).
          # scripts/ci/local.sh and CI run that; this derivation builds.
          doCheck = false;

          meta = {
            description = "Typed RISC-V assembly with Lean 4 proofs, and a binary analysis toolkit";
            homepage = "https://github.com/h5i-dev/NoCompiler";
            license = pkgs.lib.licenses.asl20;
            mainProgram = "nocompiler";
          };
        };
      });
    };
}
