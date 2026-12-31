## Quick Start Guide: WAVE DPCTF Test Suite Using Windows + WSL
### For more detailed instructions or if you are not familiar with Linux running under Windows with WSL see the WAVE_WSL_User_Guide.md or PDF in the test_suite_scripts folder.  
#### This QuickStart Guide explains how to use simple, interactive, automated scripts to install the WAVE DPCTF Test Suite on Windows with WSL using Ubuntu. The scripts enable the user to easily build, configure, run the tests, and analyze the results for users with minimal prior experience with Linux and WSL.
#### This Guide assumes the user is familiar with Linux Terminal and Windows WSL PowerShell
#### The Guide assumes the required software is already installed.
#### For details on installing the required software see: 
	Clean_uninstall_install_of_required_packages.md 

It provides a simple way to uninstall and reinstall the required packages. It can be found in the 'test_suite_scripts folder' at 

[test_suite_scripts folder on GitHub](https://github.com/cta-wave/dpctf-deploy/tree/staging/test_suite_scripts)
    
For additional details see also:

[Final Instructions — Part I: Installing Host Machine Required Software](https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md#part-i-installing-host-machine-required-software)

If you encounter problems with an install using the interactive scripts or prefer to manually install the Test Suite, see:

[Final Instructions — Part II: Build and Run the Test Suite](https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md#part-ii-build-and-run-the-test-suite)

**Required Software**
- Windows 11
- WSL (Ubuntu 22.04 recommended)
- Git (in WSL)
- Docker Engine (WSL) — NOT Docker Desktop
- PowerShell (Admin)

> [!IMPORTANT]
> **iPhone and older iPad models must not be used as the DUT.** They do not
> support Media Source Extensions (MSE); the test video will not autostart and
> the test will time out. Current iPad models with MSE support may work, but
> they are not part of the validated device matrix.

## Quick Start Instructions

#### 1 — Get test_suite_scripts
**Note:** If `test_suite_scripts` is already present at `C:\Users\<your_username>\test_suite_scripts`, skip this step.

Open Ubuntu from the Start Menu:

	git clone -b staging https://github.com/cta-wave/dpctf-deploy.git ~/dpctf-temp
	cp -r ~/dpctf-temp/test_suite_scripts /mnt/c/Users/<your_username>/test_suite_scripts
	rm -rf ~/dpctf-temp
    
The test_suite_scripts folder will be copied to your computer at C:\Users\<your_username>\test_suite_scripts. The folder will contain all of the necessary scripts and instructions needed to install and run tests using the WAVE Test Suite.

#### 2 — Build the Test Suite (First Time Only)

Run in a Linux terminal: 

	bash /mnt/c/Users/<your_username>/test_suite_scripts/build_wave_wsl.sh <your_username>

**Note:** If a previous `dpctf-deploy` folder exists, the build script backs it up automatically as `dpctf-deploy_<timestamp>`. Any recordings, results, and observation results from the prior build can be found in that backup folder under `test_recordings/`, `results/`, and `observation_results/`.

The script will prompt you for the following inputs during the build:

- **Branch or tag** (default: `staging`) — press Enter to accept `staging`, which is where the Windows/WSL2 automation path lives. You may enter a different branch or a release tag instead, but the script will warn you and ask for confirmation, because other references may not contain the files these scripts expect. For a manual build from `master`, follow [Final_Instructions_WSL2_20241220.md](https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md)
- **Build type**:
  - `1` = Full rebuild — fresh clone, clean start. Use for major version changes, corrupted state, or first-time builds. Backs up existing `dpctf-deploy` automatically.
  - `2` = Incremental update — updates the existing repo and skips unchanged content. Use for minor updates or when new tests or content have been added. Significantly faster than a full rebuild.

  **Important — clear cached content before an Incremental update that targets a new branch/tag:** The test and runner content are only cloned fresh the first time; later runs just check out the requested branch without re-checking GitHub for new commits. If you're switching to a different branch or tag than your last build, or re-testing `staging` after a new commit was merged, an Incremental update can silently keep serving the old content even though the build looks like it succeeded. Before that kind of rebuild, clear the cache first:

        cd /mnt/c/Users/<your_username>/dpctf-deploy
        rm -rf .tmp

    Then run
    
		bash /mnt/c/Users/<your_username>/test_suite_scripts/build_wave_wsl.sh <your_username>
    
    Full rebuild (`1`) is never affected by this — it already deletes `.tmp` along with everything else, so it always gets current content.
- **EULA agreement** — the script displays the EULA link and asks you to confirm. You must agree to continue. Declining exits the script.
- **Docker volume prune** (optional, full rebuild only) — removes unused Docker volumes system-wide. Press Enter to skip if unsure.

When the build completes you will see:

	BUILD COMPLETE

The EULA has been accepted and containers are running. Proceed to Step 3.

---

### 3 — Configure the Test Runner

Open **PowerShell as Administrator**:

	cd "C:\Users\<your_username>\test_suite_scripts"
	.\run_wave_admin.ps1

This script will:

- Display an EULA reminder at startup
- Prompt for:
  - 1-device or 2-device test

- Detect Host IP
- Configure networking and port forwarding
- Start Docker containers
- Configure Observation Framework (2-device only)
- Open a Notepad file with test instructions

### 4 — Run a Test

---
Follow the instructions shown in Notepad.

**Single Device Test**
- Host runs and displays the video

**Two Device Test:**

**NOTE: iPhone and older iPad models must not be used as the DUT.** They do not support MSE, so the video never starts and the test times out. Current iPad models with MSE support may work but are not part of the validated device matrix.

**NOTE: For a 2-device test, both the DUT and the Host must be on the same network (e.g. Ethernet or WiFi).**

- Host controls test
- DUT plays video
- HTTP (host IP) or HTTPS (domain)

For most 2-device tests, use HTTP / host IP.

**Note:** HTTPS/domain mode requires domain/DNS resolution and certificate trust configured for your network and DUT — this can be involved, especially on a corporate network or with a Smart TV or other DUT using a non-standard browser. See:

[README — Configure access to the test runner](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#configure-access-to-the-test-runner)
[README — Configure the Observation Framework](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#configure-the-observation-framework)

or consult your IT department for your organization's domain/DNS configuration and certificates/keys.

HTTPS requires certificates of your own, trusted by both the Host and the DUT. **Do not install the certificate authority bundled with the test suite** — its private key is published in the web-platform-tests repository, so trusting it weakens the machine against any domain, not just test traffic. If HTTPS cannot be configured for your environment, use HTTP / host IP mode instead.

Before the first 2-device test, also check the DUT's own browser and network settings. Private DNS, secure DNS, HTTPS-only modes, autoplay and DRM permissions each block tests in ways that look like a Host or network fault. See "HTTPS / Domain Mode" and the Troubleshooting appendix in the WAVE_WSL_User_Guide (the guide is in the test_suite_scripts folder).

---

### 5 — Record the Test

Record the DUT screen (or host screen for 1-device tests).

Save to:

	C:\Users\<your_username>\dpctf-deploy\test_recordings\

---
Supported formats:
- .mp4
- .mov

---

### 6 — Analyze the Recording

Open Ubuntu from the Start Menu:

	cd /mnt/c/Users/<your_username>/test_suite_scripts
	bash analyse_wave_recordings.sh

**Note:** The first time this script runs, it checks for the Device Observation Framework (DOF) Docker image. If not found, it will offer to build it automatically before proceeding. This only happens once.

---

## Daily Workflow

After initial build:

1. Run:

		./run_wave_admin.ps1
    
2. Follow Notepad instructions  
3. Run test  
4. Record  
5. Analyze  

---

## Docker Management Commands

Stop containers (open Ubuntu and run):

	cd /mnt/c/Users/<your_username>/dpctf-deploy
	docker compose down

Restart containers:

	cd /mnt/c/Users/<your_username>/dpctf-deploy
	docker compose up -d

If Docker reports that it cannot connect to the daemon, run `sudo service docker start` and try again.

---

## Troubleshooting
**For additional troubleshooting instructions, see the WAVE_WSL_User_Guide.md or PDF in the test_suite_scripts folder.**

**Note:** If a rebuild doesn't seem to include content you expected (a new test, a fix that was supposed to land, different behavior on a branch you just switched to), the most likely cause is stale cached content from a prior Incremental update rather than a problem with the new build itself. Clear the cache and rebuild:

	cd /mnt/c/Users/<your_username>/dpctf-deploy
	rm -rf .tmp
	bash /mnt/c/Users/<your_username>/test_suite_scripts/build_wave_wsl.sh <your_username>

**Note:** Encrypted-content tests can occasionally fail or time out due to a known timing-sensitive issue in the test content itself, not a problem with your setup. If it fails or times out, retry the test several times or try a different browser before restarting containers.

Restart environment:

	cd /mnt/c/Users/<your_username>/dpctf-deploy
	docker compose down
	docker compose up -d
    
View logs:

	docker logs dpctf

If restarting containers doesn't fix the problem (e.g. containers won't start, or an image is missing/damaged), see "Full Docker Reset" in the WAVE_WSL_User_Guide (the guide is in the test_suite_scripts folder).
