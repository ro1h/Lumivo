# PSN Account ID for PS5 Remote Play

Pairing Lumivo with a PS5 needs the **Account ID** of a PSN user who has signed in on that console, plus the 8-digit code the PS5 shows under **Settings → System → Remote Play → Link Device**. The Account ID is a number, usually written in Base64 (12 characters, e.g. `FYHpffQQIhE=`). It is not a password, and you only need it once: it never changes.

### Get it with Sony's own sign-in, never a third-party site
Enter your password only on Sony's sign-in page (`my.account.sony.com`).

1. **chiaki-ng** is the open-source Remote Play client Lumivo's PS5 streaming is built on. In its console registration dialog, sign in to PlayStation and copy the Account ID it fills in automatically. [chiaki-ng repository](https://github.com/chiaki-ng/chiaki-ng)

Then paste the ID into Lumivo's **PSN Account ID** field and enter the 8-digit code.

### Never paste your NPSSO cookie anywhere
Some Account ID lookup websites ask for your **NPSSO** cookie (from `ca.account.sony.com/api/v1/ssocookie`). That cookie **is your signed-in session**: whoever has it can act as you on PSN and read your purchases, email and real name. Lumivo 2.1.6–2.2.0 linked to such a site (PSNTools, which requires the NPSSO to register). If you pasted your NPSSO there or anywhere else, open your PlayStation account settings, choose **Sign out of all devices**, change your password and turn on 2-step verification.
