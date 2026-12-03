# The 7.2 kernel is EOL upstream and removed from current nixpkgs. Granite
# (OpenZFS 2.4.4 supports Linux <= 7.2) and viewfinder (sc0710 confirmed
# through 7.2) still need it, so build their kernelPackages from a dedicated
# nixpkgs pin rather than from the host's main nixpkgs.
#
# Configure the pin the same way as the host's own package set: viewfinder's
# kernelPackages include the unfree nvidia_x11 module, which nixpkgs refuses
# to evaluate unless allowUnfree is set on the instance it comes from.
{ inputs, system }:
import "${inputs.nixpkgs-kernel72}" {
  inherit system;
  config.allowUnfree = true;
}
