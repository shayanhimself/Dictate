# Signing

This matters only if you use [automatic paste](automatic-paste.md). Without a certificate the app is signed ad-hoc,
and it loses its Accessibility access after each rebuild: remove the old Dictate entry from
**System & App Protection Override**, then add the new one.

To avoid that, make a certificate once:

1. In Keychain Access, choose Certificate Assistant > Create a Certificate. Name it `Dictate`, with
   identity type Self-Signed Root and certificate type Code Signing.
2. Build as usual. `build-app.sh` uses the certificate named `Dictate` if there is one. To use another, set
   `SIGN_IDENTITY` to its name.
