{
  lib,
  amp-cli,
  fetchurl,
}:

# Amp releases the CLI several times a day, and nixpkgs' amp-cli reaches
# nixos-unstable days later. This keeps nixpkgs' packaging and swaps in the
# release pinned in amp-versions.json. To update, run ./update-amp.sh.
let
  pin = (lib.importJSON ./amp-versions.json).amp-cli;
in
amp-cli.overrideAttrs {
  inherit (pin) version;

  # The same build nixpkgs uses for x86_64-linux: AVX2 is not required.
  src = fetchurl {
    url = "https://static.ampcode.com/cli/${pin.version}/amp-linux-x64-baseline.gz";
    inherit (pin) hash;
  };
}
