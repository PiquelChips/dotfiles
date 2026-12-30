[
  rec {
    name = "pi";
    address = "piquel-pi";
    username = "piquel";
    aliases = [ name ];
    extraAddresses = [ "100.96.91.58" ];
  }
  {
    name = "ovh-1";
    # Only reachable over the tailnet.
    address = "100.88.40.104";
    username = "piquel";
  }
]
