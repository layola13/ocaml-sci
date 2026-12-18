// Test keys for the ssh examples (unit 43). Throwaway ed25519
// keys generated for examples/ssh_client.sa, ssh_sftp.sa and
// ssh_server.sa; enckey passphrase is "secret123". Host key
// fingerprint (interp form, base64 with padding):
// 8k7WqvRS0h+aYU61BYz+DM1N7lKT9AQS//UcAXYyzjw=
import { mkdirSync, writeFileSync } from "node:fs";
export const KEY_DIR = "/tmp/sa-ssh43";
export const HOSTKEY = `-----BEGIN OPENSSH PRIVATE KEY-----
b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAABAAAAMwAAAAtzc2gtZW
QyNTUxOQAAACB0b7nfY6B70pIfgWtbIjcGV2cWg0Ihrj9W2+Py2wZSIAAAAJjI9i7lyPYu
5QAAAAtzc2gtZWQyNTUxOQAAACB0b7nfY6B70pIfgWtbIjcGV2cWg0Ihrj9W2+Py2wZSIA
AAAEDFYz6BCpVqG9gQZZZ7bXrWxKdx6l3DwLuBfn7cx4gUEXRvud9joHvSkh+Ba1siNwZX
ZxaDQiGuP1bb4/LbBlIgAAAADnNhLXNzaC1leGFtcGxlAQIDBAUGBw==
-----END OPENSSH PRIVATE KEY-----
`;
export const USERKEY = `-----BEGIN OPENSSH PRIVATE KEY-----
b3BlbnNzaC1rZXktdjEAAAAABG5vbmUAAAAEbm9uZQAAAAAAAAABAAAAMwAAAAtzc2gtZW
QyNTUxOQAAACAWv7Ii0yS+80xF5nI14e5IJZGabLejmFxyVPzBMCJuPQAAAJgtXrIDLV6y
AwAAAAtzc2gtZWQyNTUxOQAAACAWv7Ii0yS+80xF5nI14e5IJZGabLejmFxyVPzBMCJuPQ
AAAEAf8K1CoUBcGkr/Fy/iU9AZON0PbyWbCkQajBcJoDb2Exa/siLTJL7zTEXmcjXh7kgl
kZpst6OYXHJU/MEwIm49AAAADnNhLXNzaC1leGFtcGxlAQIDBAUGBw==
-----END OPENSSH PRIVATE KEY-----
`;
export const ENCKEY = `-----BEGIN OPENSSH PRIVATE KEY-----
b3BlbnNzaC1rZXktdjEAAAAACmFlczI1Ni1jdHIAAAAGYmNyeXB0AAAAGAAAABCHbwh7pI
hvP4XXHD3wDpZHAAAAGAAAAAEAAAAzAAAAC3NzaC1lZDI1NTE5AAAAIGi6zekUd1gyBYY1
2GyesJ81OdkJmzPXIcYii0zwddFnAAAAoNc5E70GjMrLOG+DD6myaeO5zcejNewBtinidv
vPhl7516BzNjl5f/QJrakoOKpNzKVd5P9X9wyG+YPZUIu+GYCHfFPqoV06MKRShoKjYavX
1o3tv7bcA22gGw2LY2VxUx228OCSHf7TPm28oxUQEwtepOhYoDtsGUXUVZrTqMavHgfeEg
Ja40dH68YGIWlCjMhAujE+TaQJzIPyC6b3iII=
-----END OPENSSH PRIVATE KEY-----
`;
export function writeKeys() {
  mkdirSync(KEY_DIR, { recursive: true });
  writeFileSync(KEY_DIR + "/hostkey", HOSTKEY, { mode: 0o600 });
  writeFileSync(KEY_DIR + "/userkey", USERKEY, { mode: 0o600 });
  writeFileSync(KEY_DIR + "/enckey", ENCKEY, { mode: 0o600 });
}
