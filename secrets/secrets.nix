let
  recipient =
    name: builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile (./recipients + "/${name}.pub"));

  ssh = [
    (recipient "piquel")
    (recipient "nixosbtw")
  ];

  # Switch one file at a time after provisioning both identities.
  pq = [
    (recipient "piquel-pq")
    (recipient "nixosbtw-pq")
  ];
in
{
  "psswd.age".publicKeys = ssh;
  "wifi-env.age".publicKeys = ssh;
  "piqueld-discord-webhook.age".publicKeys = ssh;
}
