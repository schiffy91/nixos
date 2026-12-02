{ pkgs ? null, packages }:
{
  inherit (packages) btrcpy btrc-lsp;
}
