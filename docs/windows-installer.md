# Windows installer

## Per-user candidate 1.2.0

The per-user MSI targets **Windows 10 version 1809 (build 17763) or later
on x64**, including Windows 11. This is the documented Windows floor for
the bundled [Qt 6.11 runtime](https://doc.qt.io/qt-6.11/windows.html).
It reuses the 1.1.1 executable, Qt/OpenSSL/VC++ libraries, and vendor-signed
Belgian eID middleware. Windows 10 version 1809 still requires device validation.

Run the MSI normally from the Windows account that uses the browser. The package
is authored for install without administrator approval. It puts the app under
`%LocalAppData%\Programs\LetsPeppol eID Bridge` and registers `eu.webeid` for the
current user in Edge, Chrome, and Firefox. Use the official extension store
links in onboarding if the extension is missing. The existing machine-wide MSI
is the option for managed PCs where policy disallows per-user native hosts.

The per-user package upgrades earlier per-user versions under the same Windows
account. An existing machine-wide Bridge or conflicting Web eID desktop
registration must be removed first. Removing the machine-wide version may
require an administrator. The installer leaves conflicting host registrations
in place and explains how to resolve them.

To reproduce the candidate, use the build inputs below, omit `-PublicRelease`,
and add `-PerUser -Version 1.2.0 -OutputDirectory build/release/1.2.0`. The output is
`LetsPeppol-eID-Bridge-1.2.0-windows-x64-per-user-unsigned-candidate.msi`.
Pass `-PerUser` to `poc/tests/test_installer.ps1` for the per-user MSI table checks.
Run `wix msi validate` separately. The 1.2.0 candidate passed the MSI table checks,
verification of all 103 extracted payload files, and native startup on Windows 11.
ICE validation reported warnings for intentional per-user directories (ICE91)
and same-version replacement (ICE61). On the test PC, the MSI detected the
existing Chrome and Firefox machine-wide hosts and rejected that setup.

The install, repair, upgrade, uninstall, and browser signing flow need a
standard-user test on clean Windows, including version 1809. This candidate
is unsigned. A browser or Windows download warning can still appear.

## Windows 10/11 candidate 1.1.1

Version 1.1.1 lowers the installer launch requirement to **Windows 10 version
1809, build 17763, x64**, also allowing Windows 11. This follows the documented
[Qt 6.11 Windows minimum](https://doc.qt.io/qt-6.11/windows.html). Windows
7/8/8.1, earlier Windows 10 builds, 32-bit Windows and ARM64 are not targets of
this package. The executable, Qt/OpenSSL/VC++ runtime and Belgian middleware
are reused from 1.1.0; only installer requirements, packaged instructions and
build metadata change. The upgrade identity and installed paths are retained.

At the owner's request, the candidate is built without running test suites,
MSI ICE validation, the installed app or an installation. The builder performs
its normal source/binary identity and packaging prerequisites. `wix build` is
used directly; `wix msi validate` is not invoked. Compatibility with Windows
10 1809 is a dependency-based target awaiting the owner's device testing, not
a confirmed hardware result. Existing Windows 11 evidence does not establish
behavior on Windows 10. Public packaging requires a minimum-build confirmation
in addition to the existing evidence. The published 1.1.0 release is unchanged.

The candidate is `build/release/1.1.1/LetsPeppol-eID-Bridge-1.1.1-windows-x64-unsigned-candidate.msi`.
Build it with the command below using `-Version 1.1.1` and
`-OutputDirectory build/release/1.1.1`, **omitting `-PublicRelease`**.
Do not run the subsequent test commands when following this build-only request.

## Published Windows 11 release 1.1.0

The public installer is
`build/installer/LetsPeppol-eID-Bridge-1.1.0-windows-x64-unsigned.msi`.
The product name and customer instructions no longer say "Test". Its stable
upgrade identity, browser registrations, extension requests, logging and runtime
are retained. It uses the official signed Belgian DLL 5.2.0.6426, rather than
the containing test wrapper's 5.2.0.6447 version. The corresponding source archive
and rebuild/replacement instructions are bundled. The owner reported source
confirmation from Thomas Charlier at Zetes and successful signing on the clean
Windows laptop. The public package is unsigned under the publisher's selected
distribution route. Free Visual Studio Community is now installed
for this MIT project's runtime redistribution route. Qt/Mesa/OpenSSL
notices and official middleware agreements are included. Signing is optional
when choosing unsigned distribution. See
[company signing](company-code-signing.md) and [release status](release-process.md).
The earlier test packages below are retained as historical evidence.

`build/installer/LetsPeppol-eID-Bridge-0.1.3-windows-x64-test.msi` is an unsigned
private Windows 11 x64 test package. It bundles the bridge, Qt/VC++/OpenSSL
runtimes and the tested Belgian PKCS#11 DLL. It installs under
`C:\Program Files\LetsPeppol eID Bridge` with administrator approval; no global
Belgian middleware or minidriver is installed. No new repository fork is needed.

## Install on the existing test laptop

1. As the Windows user who registered the portable PoC, run:

   ```powershell
   powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\LetsPeppolPoC\register-test-host.ps1 -Action Remove
   ```

2. Keep the PoC folder for rollback. Close Edge, copy the MSI to the laptop and
   double-click it. Existing official Web eID extensions can remain enabled.
3. Restart Edge and use the existing onboarding page. The installer registers
   `eu.webeid` automatically; no helper or separate middleware installation is
   needed. Edge is the tested browser; Chrome/Firefox registration is included
   but their integration has not been exercised.

Version 0.1.1 requests installation of the official Edge and Chrome extensions
from their stores using the same 32-bit registry mechanism as upstream Web eID.
Restart the browser and accept its enable/confirmation prompt. The installer does
not bypass that prompt or introduce force-install policies. Internet access is
required; existing browser policies and a previously rejected/uninstalled external
extension can prevent installation. Store links in README.txt provide recovery.
Firefox remains a manual store install in this version.

Version 0.1.3 simplifies Finish to a reminder to save work, restart the browser
and enable Web eID when prompted. A checked Finish option opens Let's Peppol
onboarding through the default URL handler. The installer leaves browser
selection to the website, which can identify the browser actually visiting it.
It does not terminate browser processes; restart remains a user action.

Launch the MSI normally and approve the machine installation's administrator
prompt. The optional onboarding launch belongs to the UI session. Maintenance,
uninstall, silent installs and an unchecked Finish option do not launch anything.
Extension requests cover both Edge and Chrome. There is no default-browser
registry search, new helper executable or upstream application change.

Local changes in `C:\LetsPeppol\letspeppol\app\ui` add one shared Web eID setup
component to onboarding and email confirmation. An extension-unavailable error
offers the visiting browser's official store (or a choice for unknown browsers).
A native-unavailable error offers desktop-application setup guidance instead.
Cancellation/card errors retain existing handling. Store links open in a new tab;
email confirmation reminds users to reopen their email link after a reload or
restart because the token is deliberately removed from the URL. These website
changes are local and have not been deployed. Firefox installation remains manual.

Browser documentation: [Edge external installation](https://learn.microsoft.com/en-us/microsoft-edge/extensions/developer-guide/alternate-distribution-options),
[Chrome external installation and confirmation](https://developer.chrome.com/docs/extensions/how-to/distribute/install-extensions).
If automatic Firefox installation is chosen later, reuse the upstream
[Firefox installer helper](https://github.com/web-eid/wix-custom-action-firefox-extension-install)
after the user forks it. It merges the shared ExtensionSettings policy; do not
replace that entire value with a hard-coded Web eID-only policy.

An existing official store-installation request is preserved. A different source
is rejected. This MSI records ownership only for requests it creates, and removes
only those on uninstall; upgrade preserves that ownership. The browser controls
whether the extension is removed when its request disappears. Other extension
policies are not changed. No extension fork is needed for Edge/Chrome.

The native Help button, About/error support links and Windows help link point
to https://be.letspeppol.org/onboarding, including after changing UI language.

Always-on logs are in the current user's
`Documents\LetsPeppol eID Bridge\Logs\LetsPeppol-eID-Bridge.log`. Start menu
shortcuts open onboarding, instructions and the current user's Documents folder.

Uninstall through Settings > Apps > Installed apps. Own program files,
shortcuts and host registrations are removed; user logs remain. To return to
the PoC afterward, run the same helper with `-Action Install`. The MSI refuses
conflicting host registrations, including during removal if another application
has replaced one. It checks the installing user's HKCU and machine HKLM in both
views; it does not inspect other users' profiles. Co-installation with the
official Web eID native app is not supported.

The user reports installing/uninstalling 0.1.0 worked on the test laptop.
The automated MSI checks do not perform an installation; the new extension
requests and upgrade still need a physical browser/installer check. Existing
card/signing/cancellation tests remain accepted.

## Build

The `Installer application (Windows x64)` workflow reuses the portable native build with
`ELECTRONIC_ID_BEID_MODULE_PATH=APP_DIRECTORY`. Download and extract its runtime
artifact and verify SHA256SUMS.txt. It intentionally contains no Belgian DLL.
Use PowerShell 7, .NET 8 and WiX 4.0.6 with its UI and Util extensions:

```powershell
dotnet tool install wix --version 4.0.6 --tool-path build/tools/wix
build/tools/wix/wix.exe extension add --global WixToolset.UI.wixext/4.0.6
build/tools/wix/wix.exe extension add --global WixToolset.Util.wixext/4.0.6
poc/scripts/build-installer.ps1 `
  -RuntimeDirectory build/installer-help-app-runtime `
  -MiddlewareDll build/release-evidence/beid-5.2.0.6447/middleware-x64/File/beidpkcs11_64.dll `
  -MiddlewareSha256 871dd692ac8d77368758679a835d0262b33f0565580c081fb8066e0d14fcf2ad `
  -MiddlewareProvenance third-party/belgian-eid/official-5.2.0-provenance.json `
  -MiddlewareSourceArchive build/release-evidence/beid-5.2.0.6447/source-6426-built/eid-mw-5abf0ca70280320e79371faf207f427e1b852b1b-source.zip `
  -ReleaseEvidence docs/release-evidence-1.1.0.json -PublicRelease `
  -Wix build/tools/wix/wix.exe
powershell.exe -NoProfile -ExecutionPolicy Bypass -File poc/tests/test_installer.ps1 -Msi build/installer/LetsPeppol-eID-Bridge-1.1.0-windows-x64-unsigned.msi
```

The builder requires NATIVE-BUILD.json for the executable-directory native build,
checks its executable hash and the selected middleware hash/signature, stages
only runtime files, and generates separate WiX file/host fragments. Fixture
mode is only for testing authoring: its output is named FIXTURE-NOT-FOR-USE and
must never be handed to a tester. The upstream installer source is unchanged.

Recreate the source archive with `poc/scripts/build-beid-source.ps1`
against a clean, full-history revision 6426 checkout. Its generated archive hash
is recorded alongside the independently built comparison DLL; retain the archive
identified in the provenance record when reproducing this exact package.
The source archive contains all 1672 tracked files plus the generated header.
`-PublicRelease` remains unavailable for an unverified source classification,
even if a release-evidence file asserts completed hardware tests. Use the final
public filename only after the recorded source, binary-specific clean-Windows
signing and publisher-entitlement requirements are satisfied.

For cabinet verification, `wix msi decompile` with `-x` extracts actual payload
files. Pass its File directory to `poc/tests/test_installer_payload.ps1` along
with the MSI and a new OutputDirectory. Then run `test_installer_startup.py`
against the reconstructed web-eid.exe; it requests only version/quit and checks
the Documents log. WiX 4's decompiler can warn about MsiLockPermissionsEx while
extracting; the independent MSI-table test checks the actual ACL row.

The MSI-table test checks the onboarding target, launch ordering, checkbox
opt-out, UI-only action and maintenance/uninstall exclusion without launching
a browser or changing the system. The Finish screen still needs a physical
install/upgrade check on the test laptop. Website verification uses focused
Vitest recovery/rendering tests and a Vite production build. Pre-existing invoice
translation omissions/order problems prevent a clean whole-project translation
lint; new setup messages are validated in all four languages.

BUILD-INFO.json, NATIVE-BUILD.json, SHA256SUMS.txt and licence notices are included
in the package. This is not a public production release: matching Belgian DLL source remains unresolved and the publisher must record
Microsoft redistribution entitlement. Unsigned distribution is a supported choice. See [licensing](licensing.md) and [release gates](release-process.md).
