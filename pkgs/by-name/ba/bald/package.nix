# Bald as a linker for nixpkgs' compilers: bintools-wrapper (dynamic linker,
# RUNPATH, hardening flags) around the format-specific Bald entry point.
# Modelled on nixpkgs' `wild`.
{
  lib,
  stdenv,
  wrapBintoolsWith,
  bald-unwrapped,
}:

let
  # bintools-wrapper adds ELF/Mach-O flags, so only these entry points are
  # wrapped, not bald-pe or bald-wasm. The format is the *target*'s: bintools
  # run on the build machine but emit code for the target.
  linkerName =
    if stdenv.targetPlatform.isMacho then
      "bald-macho"
    else if stdenv.targetPlatform.isPE then
      "bald-pe"
    else
      "bald-elf";
  linker = lib.getExe' bald-unwrapped linkerName;
  ldWrapper = ../../../build-support/bintools-wrapper/ld-wrapper.sh;

  # clang's driver searches for these names next to the compiler it was
  # configured with. ld64.lld is what the Darwin driver looks for with
  # -fuse-ld=lld, ld.lld is the ELF/PE one.
  clangLinkerNames =
    lib.optionals stdenv.targetPlatform.isMacho [
      "ld64.lld"
      "ld64"
    ]
    ++ lib.optionals (!stdenv.targetPlatform.isMacho) [
      "ld.lld"
    ];
in
# `ld` itself stays unwrapped, unlike `wild`: a devShell would otherwise
# shadow binutils' `ld`.
wrapBintoolsWith {
  name = "bald-wrapper";
  bintools = bald-unwrapped;
  extraBuildCommands = ''
    wrap ld.bald ${ldWrapper} ${linker}

    # Bald's own binaries, unwrapped; the LTO helper is found beside the
    # resolved path.
    for binary in ${bald-unwrapped}/bin/*; do
      ln -s "$binary" "$out/bin/"
    done

    # clang's driver searches for `ld` (and `ld64.lld` with -fuse-ld=lld)
    # on PATH. In a cross build those are only exposed with the target
    # prefix, but the compiler still invokes the unprefixed name, so provide
    # an unprefixed `ld` pointing at Bald too when the wrapper did not make
    # one (it does for native builds).
    if [ ! -e "$out/bin/ld" ]; then
      ln -s ld.bald "$out/bin/ld"
    fi

    # Let clang's driver find Bald under the names it searches for. Go
    # through ld.bald so the ld-wrapper's rpath/hardening handling applies.
    for name in ${lib.concatStringsSep " " clangLinkerNames}; do
      ln -sf ld.bald "$out/bin/$name"
    done
  '';
}
