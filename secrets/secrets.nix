let
  # The recipient in `recipients/<name>.pub`. One file per key keeps the
  # post-quantum `age1pq1…` recipients, about 1,960 characters each, out of
  # this file.
  recipient =
    name: builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile (./recipients + "/${name}.pub"));

  # Piquel's personal public key
  piquel = recipient "piquel";
  users = [ piquel ];

  nixosbtw = recipient "nixosbtw";
  piquel-pi = recipient "piquel-pi";
  systems = [
    nixosbtw
    piquel-pi
  ];
in
{
  "psswd.age".publicKeys = [
    piquel
    nixosbtw
  ];

  "wifi-env.age".publicKeys = [
    piquel
    nixosbtw
  ];

  # piqueld: Discord channel webhook URL.
  "piqueld-discord-webhook.age".publicKeys = [
    piquel
    nixosbtw
  ];
}
