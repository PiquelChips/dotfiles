{ ... }:
{
  system.stateVersion = 6;

  programs.xcode = {
    enable = true;
    version = "latest";
    platforms = [
      "iOS"
      "watchOS"
    ];
  };
}
