{
  lib,
  stdenv,
  fetchgit,
  rustPlatform,
  llvmPackages,
  withLto ? true,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "bald-unwrapped";
  version = "1.0.0";

  src = fetchgit {
    url = "https://github.com/kevinheavey/bald";
    rev = "3ce64a2f13dc5f9dcde75b470c99f7a0a1f5addc";
    hash = "sha256-B9WZCbhbcT5SctgOSgSNHIijdvH8H//PM60tjRJtqAo=";
  };

  cargoLock.lockFile = "${finalAttrs.src}/Cargo.lock";

  cargoBuildFlags = [
    "--package=bald"
    "--package=bald-elf"
    "--package=bald-macho"
    "--package=bald-pe"
    "--package=bald-wasm"
  ]
  ++ lib.optional withLto "--package=bald-lto-build";

  buildNoDefaultFeatures = !withLto;

  # The embedded LTO helper is compiled at build time against this LLVM.
  env = lib.optionalAttrs withLto {
    LLVM_CONFIG = "${lib.getDev llvmPackages.llvm}/bin/llvm-config";
    CXX = "${llvmPackages.clang}/bin/clang++";
    # Keeps the LLVM -dev output out of the runtime closure.
    NIX_CFLAGS_COMPILE = "-ffile-prefix-map=${lib.getDev llvmPackages.llvm}=/llvm-dev";
  };

  disallowedReferences = lib.optionals withLto [
    (lib.getDev llvmPackages.llvm)
    llvmPackages.clang
  ];

  # The test suite needs cross toolchains, qemu and wine.
  doCheck = false;

  postInstall = lib.optionalString withLto ''
    # Prebuilt helper (libbald-lto-<major>.so/.dylib) beside the linkers, so
    # LTO works without a writable cache. Native builds only: build.rs rejects
    # cross-compiling.
    if [ "${stdenv.buildPlatform.system}" = "${stdenv.hostPlatform.system}" ]; then
      $out/bin/bald-lto-build \
        --llvm-config "$LLVM_CONFIG" --cxx "$CXX" --install-dir $out/bin || \
        echo "warning: bald-lto-build unavailable; LTO helper not installed" >&2
    fi
  '';

  passthru = {
    inherit llvmPackages;
    llvmMajor = lib.versions.major llvmPackages.llvm.version;
  };

  meta = {
    description = "Fast linker for ELF, Mach-O, PE/COFF and WebAssembly";
    homepage = "https://github.com/kevinheavey/bald";
    license = lib.licenses.mit;
    mainProgram = "bald";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
})
