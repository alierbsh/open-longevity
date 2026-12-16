# Security

Open Longevity works out everything on your iPhone. There is no account and no server, and nothing leaves the phone except a summary for your own Apple Watch. If you find a way around that, please report it privately. That includes health data leaving the device, another app reading what this one keeps, or a crash that someone else can cause.

## Reporting a vulnerability

Use GitHub's private reporting: the **Security** tab, then **Report a vulnerability** ([direct link](https://github.com/alierbsh/open-longevity/security/advisories/new)). Please don't open a public issue for it.

Say what you did, what happened, and on which iOS version and commit. Reports are answered as soon as possible, and the fix is credited to you unless you'd rather not be named.

## What is covered

- The iPhone app, its widgets and the watch app (`OpenLongevity/`)
- The engine that does the arithmetic (`Engine/`)
- The GitHub workflows (`.github/`)

Only the latest commit on `main` is supported. The probe app (`Probe/`) is a development tool and is not shipped.

## How the app protects your data

The README's [Private by design](README.md#private-by-design) section lists it: files that are unreadable while the phone is locked and, the lifting log you type yourself aside, kept out of backups, no network code, a check on everything other apps write to Health, and private values on the Lock Screen.
