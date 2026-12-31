## User Guide: WAVE DPCTF Test Suite Using Windows + WSL

#### This guide explains how to use simple, interactive, automated scripts to install the WAVE DPCTF Test Suite on Windows with WSL using Ubuntu. The scripts enable the user to easily build, configure, run the tests, and analyze the results for users with minimal prior experience with Linux and WSL.

#### The Guide assumes the required software is already installed.
#### For details on installing the required software see:

	Clean_uninstall_install_of_required_packages.md

It provides a simple way to uninstall and reinstall the required packages. It can be found in the `test_suite_scripts` folder at https://github.com/cta-wave/dpctf-deploy/tree/staging/test_suite_scripts. For additional details see also:

[Final Instructions — Part I: Installing Host Machine Required Software](https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md#part-i-installing-host-machine-required-software)

If you encounter problems with an install using the interactive scripts or prefer to manually install the Test Suite, see:

[Final Instructions — Part II: Build and Run the Test Suite](https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md#part-ii-build-and-run-the-test-suite)


#### OVERVIEW: Building and Running the WAVE DPCTF Test Suite

The initial build and test workflow consists of four steps:
- Build the Test Suite
- Configure the Test Environment
- Run a Test
- Analyze the Recording

Most users will only perform the build step once.

#### Required Software
* Windows 11
* WSL with Ubuntu
* Git for Ubuntu/WSL
* PowerShell
* Docker Engine for Ubuntu/WSL — NOT Docker Desktop

> [!IMPORTANT]
> **iPhone and older iPad models must not be used as the DUT.** They do not
> support Media Source Extensions (MSE); the test video will not autostart and
> the test will time out. Current iPad models with MSE support may work, but
> they are not part of the validated device matrix.

See above links for additional details.

##### Verify the Required software installation prior to building the WAVE Test Suite

To ensure installation was successful, run the following commands in a bash terminal:

	docker --version
	docker compose version

Both should return the version of the install.
If the Compose plugin is not installed, run:

	sudo apt-get update
	sudo apt-get install docker-compose-plugin

Then recheck the version to confirm it is installed.

##### To test if Docker is running correctly, in a bash terminal run:

	docker run hello-world

This command should return the message Hello from Docker

#### If it does not, or you get errors, review the installation of the required software at:

[Final Instructions for Installing the WAVE Test Suite on Windows with WSL2](https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md)

### Important NOTE

At the end of the day, or if you will not be running tests for a prolonged period, it is good practice to stop all Docker containers. Test results are written to the `results` folder outside the containers, so stopping or recreating a container does not lose data.

To stop the containers run:

	cd /mnt/c/Users/<your_username>/dpctf-deploy
	docker compose down

To restart the containers run:

	cd /mnt/c/Users/<your_username>/dpctf-deploy
	docker compose up -d

After a Host PC restart the Docker service may not be running. If Docker reports that it cannot connect to the daemon, run `sudo service docker start` and try again.

#### Typical Daily Workflow

1. Run

		run_wave_admin.ps1
2. Follow the instructions shown in Notepad
3. Run the test
4. Record the Host (single device test) or DUT (2-device test) screen
5. Save the recording
6. Run

		bash analyse_wave_recordings.sh


#### Folder Structure

After setup, the following folder structure will exist on your machine:

''''
C:\\Users\<username>\
├─ test_suite_scripts\
│  ├─ build_wave_wsl.sh
│  ├─ run_wave_admin.ps1
│  ├─ analyse_wave_recordings.sh
│  ├─ 1_Device_Test.md
│  ├─ 2_Device_Test.md
│  ├─ 1_Device_Test_CURRENT.md
│  ├─ 2_Device_Test_CURRENT.md
│  ├─ WAVE_WSL_QuickStart_Guide.md
│  └─ WAVE_WSL_User_Guide.md
│
├─ dpctf-deploy\
│  ├─ config.json
│  ├─ docker-compose.yml
│  ├─ observation-config.ini
│  ├─ certs
│  ├─ results
│  ├─ test_recordings
│  ├─ test_recordings_backups
''''

&#x20;   | Folder | Description |
    |------|-------------|
    | test_suite_scripts | Automation scripts and guides — copied from the repo in Step 1 |
    | dpctf-deploy | Main WAVE Test Runner installation |
    | results | Stores test session results |
    | test\_recordings | Place recordings here before analysis — created automatically during build |
    | test\_recordings\_backups | Backup copies of original recordings — created automatically during build |


### FIRST TIME SETUP

Perform this section once when installing the test suite.

##### Step 1 — Get test_suite_scripts

Open Ubuntu from the Start Menu.

In the terminal, clone the repository. This is a lightweight download — it contains scripts, guides, and configuration files only. The large build downloads happen later when the build script runs.

	git clone -b staging https://github.com/cta-wave/dpctf-deploy.git ~/dpctf-temp

Copy the test_suite_scripts folder to your Windows user folder:

	cp -r ~/dpctf-temp/test_suite_scripts /mnt/c/Users/<your_username>/test_suite_scripts

Replace `<your_username>` with your Windows username. Example:

	cp -r ~/dpctf-temp/test_suite_scripts /mnt/c/Users/johndoe/test_suite_scripts

Remove the temporary clone — it is no longer needed:

	rm -rf ~/dpctf-temp

Verify the folder was created and contains the expected files:

	ls /mnt/c/Users/<your_username>/test_suite_scripts

You should see:

	build_wave_wsl.sh
	run_wave_admin.ps1
	analyse_wave_recordings.sh
	Analyse_Recording_Instructions.md
	1_Device_Test.md
	2_Device_Test.md
	WAVE_WSL_QuickStart_Guide.md
    WAVE_WSL_QuickStart_Guide.pff
	WAVE_WSL_User_Guide.md
    WAVE_WSL_User_Guide.mpdf
    Clean uninstall_Install of required packages.md
     Clean uninstall_Install of required packages.pdf
    README.md

If any files are missing, repeat the copy step above before continuing.

##### Step 2 — Build the Test Suite

In the same Ubuntu terminal, run the build script:

	bash /mnt/c/Users/<your_username>/test_suite_scripts/build_wave_wsl.sh <your_username>

Example:

	bash /mnt/c/Users/johndoe/test_suite_scripts/build_wave_wsl.sh johndoe

###### What the build script does

The script will automatically:

* Clone the dpctf-deploy repository into `C:\Users\<your_username>\dpctf-deploy\`
* Check out the selected branch or release tag
* Build the WAVE Test Runner
* Import test content
* Set EULA agreement in docker-compose.yml
* Optionally remove unused Docker volumes (if selected)
* Start the Docker containers
* Create the `test_recordings` and `test_recordings_backups` folders inside `dpctf-deploy`
* Copy test_suite_scripts to `C:\Users\<your_username>\test_suite_scripts\`

Note: The large downloads (test content, Docker images) occur during this step. Build time will vary depending on your internet connection speed but may take 30 minutes or more. Wait until it is complete.

###### Interactive Prompts During the Build

The script will prompt you for the following inputs as the build progresses. Press Enter to accept the default value shown in brackets, or type a value and press Enter.

**1. Branch or tag** [default is staging]

	Enter branch or tag [staging]:

Press Enter to accept `staging`. The Windows/WSL2 automation path lives on that branch, and it is where Windows/WSL2 users are directed.

You may instead type a different branch name or a release tag (for example `v4.0.0`). The script will warn you and ask for confirmation before continuing, because other branches and tags may not contain the files or build steps these scripts expect. The same reference is applied to the test and runner repositories, so all three stay on matching code.

To build from `master`, follow the manual instructions in [Final_Instructions_WSL2_20241220.md](https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md) rather than using these scripts.

**2. EULA Agreement** — appears after import.sh completes

	Have you reviewed and agreed to the EULA? [y/N]:

The script displays the EULA link and requires confirmation before proceeding:

[README — Agree to the EULA](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#agree-to-the-eula)

- Enter `y` if you agree to the EULA license and continue. The script will set `AGREE_EULA: "yes"` in docker-compose.yml automatically.
- Press Enter or type `N` to decline. **The script will exit.** You must re-run and accept the EULA to continue.
- On a rebuild, if EULA was previously accepted, this prompt is skipped automatically.

**3. Docker volume prune** — appears after EULA, before containers start

	Run docker volume prune now? (y/N):

The script will ask if you want to remove unused Docker volumes from your system before starting the containers. This is optional cleanup.

- Enter `y` to remove unused volumes (affects all Docker projects on this machine, not only WAVE)
- Press Enter or type `N` to skip

If you are unsure, skip this step by pressing Enter.

###### When the build finishes

You should see:

	BUILD COMPLETE

The EULA has been accepted and the Docker containers are running. No further EULA action is required. Proceed directly to Step 3.

##### Step 3 — Configure the Test Runner

Open PowerShell as Administrator.

To do this:
1. Click Start
2. Search for PowerShell
3. Right-click
4. Select Run as Administrator

Change directory to the test_suite_scripts folder (Include the quotation marks):

	cd "C:\Users\<your_username>\test_suite_scripts"

Run the configuration script:

	.\run_wave_admin.ps1

**Note:** The script displays an EULA reminder at startup. If the test runner appears non-functional after setup, verify that EULA was accepted during the build step.

###### What this script does

The script:

Prompts for:

- 1-device or 2-device test
- HTTP (host IP) or HTTPS (domain)

Then automatically:

- Detects Host IP
- Updates configuration file (for HTTP tests)
- Configures port forwarding
- Starts Docker containers
- Opens a live log window
- Generates test instructions

A Notepad window will open showing instructions for running a test. These instructions contain the correct URLs for the current network configuration.

#### Configure Access to the Test Runner

To allow the Test Runner to access other devices (2-Device Tests), use a Domain Name instead of an IP address, or for tests that require HTTPS with valid certificates, see:

[README — Configure access to the test runner](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#configure-access-to-the-test-runner)


#### Configure the Observation Framework

For additional details on configuring the Observation Framework see:

[README — Configure the Observation Framework](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#configure-the-observation-framework)

**1-Device Testing**
- observation-config.ini is not required for 1-device/HTTP testing

**2-device HTTP testing**
- Created automatically if missing
- If an existing file is present it is preserved
- Only test_runner_url is updated

**HTTPS / Domain Mode**

Use only if BOTH devices:

- Resolve the domain to the Host IP
- Trust the certificate

Otherwise use HTTP / host IP.

**Note:** Setting up domain/DNS resolution and certificate trust for HTTPS/domain mode is specific to your network and device and can be involved, particularly on a corporate network, or when using a Smart TV or other DUT with a non-standard browser. See:

[README — Configure access to the test runner](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#configure-access-to-the-test-runner)
[README — Configure the Observation Framework](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#configure-the-observation-framework)

or consult your IT department to obtain the domain/DNS configuration and certificates/keys and assist in creating the configuration file needed for your environment.

**Supply your own certificates.** Obtain them from your IT department, or generate them with whatever tool your organisation uses for internal test certificates. The certificate must cover every name the Test Runner serves from, and its issuing certificate authority must be trusted by both the Host and the DUT. The README sections above describe where the files go and how to reference them in `config.json`.

**Do not install the certificate authority bundled with the test suite.** If you supply no certificates of your own, the Test Runner falls back to a certificate authority whose private key is published in the web-platform-tests repository. Anyone holding that key can issue a certificate for any domain that a machine trusting it would accept. Installing it into a trusted root store therefore weakens that machine against the entire internet, not just against test traffic — an unacceptable trade on any device also used for mail, banking or corporate access.

The failure you see without trusted certificates is misleading, so it is worth recognising: the DUT reports a connection reset or cannot reach the site, while the Host's own pages keep working. That is because WSL2 routes the Host's `localhost` traffic directly and never uses the network path the DUT depends on, so the Host never exercises the certificate at all.

Two practical notes once your own certificates are in place:

- Install only the **certificate authority** on the DUT. The certificate and private key belong on the Host alone, and the private key should never leave it.
- Quit and reopen the browser afterwards. Browsers cache certificate verification results and any exception previously clicked through, and Firefox reads the Windows certificate store only at startup.

If HTTPS cannot be configured for your environment, use **HTTP / host IP** mode instead. Every test that does not itself require encrypted content runs identically over HTTP.

**Arranging DNS for the device under test.** A phone, tablet or TV has no editable hosts file, so a real DNS answer on the network is the only way it can resolve the Test Runner's domain. In most organisations that means asking IT for a record pointing the domain at the Host's address.

Three things worth settling when you ask:

- The domain used by the Test Runner is in the reserved `.test` top-level domain, which exists for exactly this purpose and is never delegated publicly. It cannot collide with a real internet name, and a resolver that answers for it is not overriding anything.
- Ask for the record to be served over **IPv6 as well as IPv4** if the network provides both. A device given IPv6 resolvers will use them, and a record that exists only on the IPv4 side will appear to be missing.
- The record points at **one Host**. If you later move the Test Runner to another machine, the record has to be updated — it does not follow automatically, and the Host continues to work for itself either way, so the failure appears only on the DUT.

If the record cannot be arranged, the Test Runner can still be reached by the Host's IP address for tests that do not require encrypted content, since encrypted playback needs a secure context and therefore a name the certificate covers.

##### Step 4 — Run a Test

###### NOTE: Before proceeding, and for additional details on how to record and run a test, see Phase 2:

[README — Phase 2: Test execution and recording](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#phase-2-test-execution-and-recording-to-be-performed-by-tester)

Follow the instructions displayed in the Notepad window.

* The instructions contain the correct URLs to enter into a browser for the current network configuration and the type of test (1-Device or 2-Device) selected.

Two types of tests are supported:

* **Single Device Test:** One device is both the Host and the Device Under Test (DUT).

  * The host controls the test. Once the test begins a second tab opens and displays the video for recording.

  NOTE: Switch to the second tab IMMEDIATELY when the test begins and IMMEDIATELY begin recording it for later analysis. STOP recording when the test is complete. Ensure your cursor is not on the screen when the test begins. 

* **Two Device Test:** This test uses two devices: a Host (PC) and a Device Under Test (DUT). 

**NOTE: iPhone and older iPad models must not be used as the DUT.** They do not support MSE, so the video never starts and the test times out. Current iPad models with MSE support may work but are not part of the validated device matrix.

**NOTE: For a 2-device test, both the DUT and the Host must be on the same network (e.g. Ethernet or WiFi).**

**NOTE: Check the DUT's browser and network settings before the first 2-device test.** Several defaults on phones and tablets prevent a test from running, and every one of them looks like a Host or network fault from the Host's side — the Host's logs show nothing wrong. Check these on the DUT once, before blaming the Host:

**Edge behaves like Chrome** throughout, with the same settings in the same places. Where Chrome is named below, Edge applies too.

**Settings that stop the name resolving.** The symptom is identical for all of them: the domain name is not found while the Host's IP address still works.

| Setting | Where to find it | Required |
|---|---|---|
| Android **Private DNS** | Settings → Network & internet → Private DNS | **Off** |
| Chrome **Use secure DNS** | Chrome → ⋮ → Settings → Privacy and security | **Off** |
| Firefox **DNS over HTTPS** | Firefox → ⋮ → Settings → Privacy and security | **Off** |

Each of these sends the query to a public resolver that has never heard of your internal name, so your DNS entry is never consulted. Android's Private DNS defaults to **Automatic**, which does exactly this, and updates re-enable it.

**Settings that let the page load but stop the test starting.** These rewrite `http://` requests to `https://`, reaching a port that is either closed or serving a different certificate.

| Setting | Where to find it | Required |
|---|---|---|
| Chrome **Always use secure connections** | Chrome → ⋮ → Settings → Privacy and security → Security | **Off** |
| Firefox **HTTPS-Only Mode** | Firefox → ⋮ → Settings → Privacy and security | **Off** |

**Settings that block playback.** The page loads and the video does not start.

| Setting | Where to find it | Required | Symptom |
|---|---|---|---|
| Chrome **Sound** | Chrome → ⋮ → Settings → Site settings → Sound | Allow | Stalls at the first frame, then times out |
| Firefox **Autoplay** | Firefox → ⋮ → Settings → Site permissions → Autoplay | **Allow audio and video** | Same |
| Chrome **Protected content** | Chrome → ⋮ → Settings → Site settings → Protected content | Allow | Unencrypted tests pass, encrypted tests stall |
| Firefox **DRM-controlled content** | Firefox → ⋮ → Settings → Site permissions → DRM-controlled content | **Allowed** | Same |

Firefox for Android defaults autoplay to "Block audio only", which is enough to stall a test with sound. The setting required is "Allow audio and video", not merely dismissing a prompt.

If unencrypted tests pass and encrypted tests stall at the first frame, that asymmetry means a DRM permission and nothing else — a certificate or network fault would block both equally.

**Permissions are stored per site.** A permission you previously denied overrides the global setting for that site. Clear the site's permissions, then close the browser fully from the recents list; backgrounding it is not enough, because permissions are read when the page loads.

**Use the domain, not the Host's IP address, for real tests.** A browser treats `http://<host-ip>:8000` and `http://web-platform.test:8000` as different sites, so permissions granted for one do not apply to the other. Testing by IP means re-granting everything, and losing it again whenever the Host's address changes.

**On a mobile DUT, also check these.**

| Setting | Required | Why |
|---|---|---|
| Mobile data | Off during testing | A phone treats a WiFi network with no internet as degraded and silently switches to mobile data, where an internal name cannot resolve at all |
| Battery optimisation for the browser | Off | Suspending the browser mid-test produces failures that look like test faults |
| Static IP and DNS settings | Re-check each session | These are stored per network and have been observed reverting to DHCP after updates, which silently discards the DNS entry |

The last one is worth the habit. A reverted entry gives `DNS_PROBE_FINISHED_NXDOMAIN` in Chrome or "address not found" in Firefox, with nothing on the Host changed, and it has recurred more than once.

**If a run fails for no apparent reason, check that the DUT's network still has internet.** A DNS server or access point that has lost its uplink causes the phone to abandon the test network, and the failure appears to come from nowhere.

On Android, **Chrome is the recommended DUT browser.** Firefox for Android has proved unreliable for encrypted tests and for trusting user-installed certificate authorities.

**iPhone and older iPad models must not be used as the DUT**, as noted in the requirements above — they lack Media Source Extensions, so the video never starts and the test times out. Current iPad models with MSE support may work but are not part of the validated device matrix. If a test stalls at the first frame on an iPhone or an older iPad, that is this limitation rather than a fault in your setup.

  * The Host PC controls the test.
  * The test video is displayed by the DUT (Phone / Tablet / TV) for recording on a separate device (camera or phone camera).

  NOTE: Start recording the DUT screen IMMEDIATELY when the test begins and stop recording when the test is complete.

##### Step 5 — Record and Save the Test Video

* After the test finishes, stop recording.
* Transfer and save the video to:

		C:\Users\<your_username>\dpctf-deploy\test_recordings\

Supported formats:

	.mp4
	.mov

##### Step 6 — Analyze the Recording

* Open Ubuntu from the Start Menu.

		cd /mnt/c/Users/<your_username>/test_suite_scripts

* Run the analysis script:

		bash analyse_wave_recordings.sh

**First run:** The script checks for the Device Observation Framework (DOF) Docker image. If not found, it will offer to build it automatically before proceeding. This only happens once — on subsequent runs the image is already present and analysis begins immediately.

The script will:

* Check for and optionally build the DOF image (first run only)
* Display available recordings
* Prompt you to select a file
* Allow optional analysis settings
* Back up the original recording to `dpctf-deploy/test_recordings_backups`
* Run the Device Observation Framework

The original recording (e.g.):

		IMG_3824.mp4

becomes:

		IMG_3824_dpctf_<token>.mp4
		IMG_3824_dpctf_<token>.wav

The `<token>` identifies the test session. Write it down or save it to make it easier to review the test and results later.

#### Daily Workflow

The build step only needs to be performed once unless updating the test suite.

After the first build, the normal workflow is:

Run in PowerShell as Administrator:

	cd "C:\Users\<your_username>\path\to\script\folder"
    ./run_wave_admin.ps1

Follow the Notepad instructions, run a test, and analyze the recording.
Note: If you get an error e.g. "execution policy block", run the following instead: 

	Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process; ./run_wave_admin.ps1

#### Rebuilding the Test Suite

Rebuild when:

* Switching repository branches
* Updating to a new release
* Rebuilding Docker images

To rebuild, run in a terminal:

	bash /mnt/c/Users/<your_username>/test_suite_scripts/build_wave_wsl.sh <your_username>

The script will prompt you for the branch or tag, making it straightforward to target a specific reference without editing the script. If EULA was previously accepted, that step is skipped automatically.

If `dpctf-deploy` already exists, the script also asks you to choose a build type:

* `1` = Full rebuild — deletes and re-clones everything from scratch.
* `2` = Incremental update — updates the existing `dpctf-deploy` repo in place and reuses previously downloaded test and runner content where possible. Faster, but see the note below.

**Important:** Incremental update only re-checks GitHub for the `dpctf-deploy` repo itself. The test and runner content underneath it are cloned once and then just checked out again on every later build — they are never re-fetched. So if you're switching to a different branch or tag than your last build, or re-testing `staging` after a fix was merged, an Incremental update can silently keep serving the old content even though the build reports success. Before that kind of rebuild, clear the cached content first:

	cd /mnt/c/Users/<your_username>/dpctf-deploy
	rm -rf .tmp

Then run the build script again. Full rebuild does not need this — it already deletes `.tmp` along with everything else, so it always starts clean.

**Every rebuild replaces the `test_suite_scripts` folder** with the version in the branch or tag being built, in both locations: `C:\Users\<your_username>\test_suite_scripts` and the copy inside `dpctf-deploy`. If you have edited any of those files, your versions are not kept.

The existing folder is moved aside first, to a timestamped name beside it such as `test_suite_scripts_20261203_142500`, and the script prints the name. Anything you need is in there. These accumulate, one per rebuild, so delete the old ones occasionally.

If the move fails — most often because a file in the folder is open, or a terminal or Explorer window is inside it — the script stops with an error rather than continuing. Close whatever is using the folder and re-run.

Then re-run in PowerShell as Administrator (in the test_suite_scripts folder):

	./run_wave_admin.ps1

#### Troubleshooting

Key Notes:
- Use a 1-device test first after build to verify the setup
- Prefer HTTP unless HTTPS is fully configured on all devices
- Verify the Test Runner URL loads in a browser before starting a test
- If a rebuild doesn't seem to include content you expected (a new test, a fix that was supposed to land, different behavior on a branch you just switched to), this is almost always stale cached content from a prior Incremental update, not a problem with the new build. See "Rebuilding the Test Suite" above — clear `.tmp` inside `dpctf-deploy` and rebuild.

If the test fails to run, stalls, or appears not to complete:

* **Note:** Encrypted-content tests can occasionally fail or time out due to a known timing-sensitive issue in the test content itself, not a problem with your setup. If it fails or times out, retry the test several times or try a different browser before troubleshooting further.
* Allow the test to run until it times out or returns "completed" — this can take several minutes.
* Retry the test.
* Try using a different browser.
* Restart the container and repeat the test. Open Ubuntu and run:

		cd /mnt/c/Users/<your_username>/dpctf-deploy
		docker compose down
		docker compose up 

* View container logs for additional information:

		docker logs dpctf

* Verify test runner URLs are correct.

  For HTTP:

		http://<host_ip>:8000/_wave/index.html

  For HTTPS:

		https://web-platform.test:8443/_wave/index.html

##### Full Docker Reset

If containers fail to start, or an image is missing or damaged, and restarting containers (above) does not fix it, do a full reset before rebuilding rather than trying to fix individual pieces. This is most often needed after the Host PC lost power or crashed while Docker was running.

**1. Stop all running containers:**

	docker stop $(docker ps -a -q)

**2. Remove all stopped containers:**

	docker container prune

**3. Remove all images:**

	docker image prune -a

**Note:** This is different from the "docker volume prune" prompt in the build script below — that only clears persisted data volumes, not images, and won't fix a damaged or missing image on its own.

**4. Rebuild the Test Suite.** See "Rebuilding the Test Suite" above (Step 2), and answer "y" when asked to run `docker volume prune` for a complete reset. The rebuild also rebuilds the DOF image automatically — no separate manual step is needed.

For additional troubleshooting assistance, see: "Appendix -- Troubleshooting" at the end of this Guide. 

For additional troubleshooting assistance, or to build the test suite manually from scratch, see:
[Final Instructions for Installing the WAVE Test Suite on Windows with WSL2](https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md)

[README — Getting started with WAVE Streaming Media Test Suite - Devices](https://github.com/cta-wave/dpctf-deploy/tree/staging?tab=readme-ov-file#getting-started-with-wave-streaming-media-test-suite---devices)

---

## Appendix — Troubleshooting

Each entry below is a symptom you can observe, the cause behind it, and what to do. The entries are ordered roughly by how often they occur.

Nearly all 2-device problems fall into one of three groups: the DUT cannot resolve the name, the DUT cannot reach the port, or the DUT reaches the Test Runner but refuses to play the video. The first check that separates them is to open the Test Runner on the DUT using the Host's **IP address** instead of the domain name:

	http://<host_ip>:8000/_wave/index.html

If that loads and the domain name does not, the problem is name resolution and nothing else. If neither loads, it is network or port related. If both load but no video plays, it is a DUT playback setting.

---

### The DUT cannot reach the Test Runner

**Symptom:** The DUT reports "cannot reach the site", "address not found" or "unable to connect", while the Test Runner opens normally on the Host.

**Cause:** WSL2 routes the Host's own `localhost` traffic straight into the WSL virtual machine, so the Host never uses the network path the DUT depends on. The Host working therefore tells you nothing about whether the DUT can connect. Several different faults produce this one symptom.

**Action,** in order:

1. Confirm both devices are on the **same network**. Ethernet and WiFi are both fine, but they must be the same subnet. A Host on Ethernet and a DUT on a guest WiFi network cannot reach each other.
2. Open the Test Runner on the DUT by the Host's **IP address** as shown above. If that works, skip to "The DUT cannot resolve the domain name".
3. On the Host, confirm the port forwarding still matches WSL's current address:

		wsl hostname -I
		netsh interface portproxy show all

   The **first** address from `wsl hostname -I` must match the `Connect to` column. WSL takes a new address on most reboots, which leaves the forwarding stale. Re-run `run_wave_admin.ps1` to correct it.

4. **Check the Host's network profile.** Windows blocks almost all inbound traffic on a network it classifies as Public, regardless of firewall rules, and it defaults new network connections to Public. In PowerShell:

		Get-NetConnectionProfile

   If `NetworkCategory` reads `Public`, that is the cause. As Administrator:

		Get-NetConnectionProfile | Set-NetConnectionProfile -NetworkCategory Private

   This is easy to miss because everything else looks correct — the port forwarding matches, the firewall rules exist, and the Host serves its own pages perfectly. A managed corporate machine may not permit changing the profile, in which case create the firewall rules with `-Profile Any` so they apply regardless.

5. Check the Host's firewall allows inbound connections on ports 8000 and 8443. Create the rules with `-Profile Any` so they survive the network being reclassified:

		New-NetFirewallRule -DisplayName "WAVE Test Runner 8000" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Any
		New-NetFirewallRule -DisplayName "WAVE Test Runner 8443" -Direction Inbound -Protocol TCP -LocalPort 8443 -Action Allow -Profile Any

6. **Confirm the containers are actually running.** They stop when WSL restarts or the machine reboots, and the port forwarding then has nothing to forward to — a timeout indistinguishable from a firewall block.

		docker ps

**Two notes on misleading results:**

A successful `Test-NetConnection` from the DUT does **not** prove the path is good. Stale port forwarding accepts the connection and then resets it, so the test reports success while the browser still fails.

**A 404 from an IP address URL is success, not a fault.** The Test Runner routes by the `Host` header, and an IP address matches nothing in its configuration, so a healthy server answers `http://<host-ip>:8000/_wave/index.html` with 404. When testing reachability, a 404 means you reached it; a timeout means you did not.

---

### The DUT cannot resolve the domain name

**Symptom:** The Host's IP address works on the DUT, but the domain name does not.

**Cause:** Either the DUT is not being given the right answer, or it never asks. Phones and tablets have no editable hosts file, so they depend entirely on DNS.

**Action:**

1. Confirm your DNS server returns the Host's address for the name. From the Host:

		nslookup web-platform.test <your_dns_server_ip>

2. If DNS is correct but the DUT still fails, the DUT is bypassing it. Check the settings in the table under "Two Device Test" above — Android **Private DNS**, Chrome **Use secure DNS** and Firefox **DNS over HTTPS** all send the query to a public resolver that has never heard of your internal name. All three must be **off**.
3. **Check whether the DUT is resolving over IPv6.** On a network that provides IPv6, a phone or tablet configures IPv6 addressing automatically and may send its queries to the IPv6 resolvers that network advertises — ignoring any IPv4 DNS server you set by hand. The DUT's network details list those resolvers, usually greyed out and not editable. The result is identical to every other DNS failure, while the IPv4 setting you changed looks perfectly correct.

   Where your organisation's DNS holds the record, ask for it to be served over IPv6 as well as IPv4. Where you have pointed the DUT at a DNS server by hand, note that phones have no per-network IPv6 switch, so the IPv6 path has to be removed at the network rather than on the device.

4. After changing anything, toggle the DUT's WiFi off and on to clear its resolver cache.

**Note:** Operating system and browser updates on the DUT commonly re-enable these settings. If a 2-device test stops working after an update and nothing on the Host changed, check them first. The DUT's own IP and DNS settings are stored per network and have been seen reverting to automatic after an update, which silently discards a DNS server you entered by hand.

**Note:** Some DNS servers and firewalls apply rebinding protection, which discards an answer that maps a name to a private address. If your resolver returns the Host's address when queried directly but the DUT still receives nothing, check whether that is in effect for the DUT's network.

---

### Certificate errors on the DUT

**Symptom:** A security warning, "connection reset", or an untrusted-certificate error on the DUT when using HTTPS.

**Cause:** The certificate authority that signed the Test Runner's certificate is not trusted by the DUT, or the certificate does not cover the name being requested.

**Action:**

1. Install your **certificate authority** on the DUT — not the certificate and never the private key. On Android this is Settings → Security → Encryption & credentials → Install a certificate → **CA certificate**, and it requires a screen lock PIN to be set.
2. Confirm the certificate covers the name. On the Host, in Ubuntu:

		openssl x509 -in certs/certificate.pem -noout -ext subjectAltName

   The Test Runner serves from many subdomains, so the certificate needs wildcard entries covering them, not only the bare domain.

3. Fully quit and reopen the browser. Firefox reads the Windows certificate store only at startup, and all browsers cache both verification results and any exception previously clicked through.

**Note:** Clicking through a certificate warning does generally allow tests to run. If you have clicked through and the test still fails, the certificate is not the cause — look at the playback settings next.

---

### The test stalls at the first frame and times out

**Symptom:** The Test Runner loads on the DUT and the session starts, but the video shows one frame or none, then the test times out.

**Cause:** The browser is refusing to play the video. This is a DUT setting, not a Test Runner fault, and the Host's logs will show nothing wrong.

**Action:**

- **If the DUT is a computer,** click once anywhere on the page before starting the test. Desktop browsers may block playback until the page has received a click, and typing the URL does not count.
- **If unencrypted tests pass but encrypted tests stall,** the browser is blocking DRM. In Firefox, set Site permissions → **DRM-controlled content** → Allowed. This asymmetry is diagnostic: a certificate or network fault would block both equally.
- **If both stall,** check the browser's **autoplay** permission allows audio and video. Firefox for Android defaults to blocking audio, which is enough to stall a test with sound.
- Any permission you previously denied is stored per site and overrides the global setting. Clear the site's permissions, then fully close and reopen the browser — backgrounding it is not enough.

---

### The test never starts on the DUT

**Symptom:** The Test Runner's page loads on the DUT and stays there. Starting the session on the Host changes nothing, and the DUT's address never changes.

**Cause:** Most often the DUT's browser is rewriting the Test Runner's requests. Chrome's **Always use secure connections** and Firefox's **HTTPS-Only Mode** upgrade `http://` to `https://`, reaching a port that is either closed or presenting a different certificate.

**Action:** Turn both off on the DUT. On a managed corporate device these may be enforced by policy and cannot be changed, in which case use HTTPS mode throughout with your own trusted certificates.

---

### Docker is not running after a restart

**Symptom:** `docker` commands report that the daemon is not running, or the Test Runner does not respond after the Host has rebooted.

**Cause:** The Docker service inside WSL does not start automatically.

**Action:** In Ubuntu:

	sudo service docker start
	docker ps

If the containers are stopped rather than missing, start them without rebuilding:

	cd /mnt/c/Users/<your_username>/dpctf-deploy
	docker compose up

Results are stored outside the containers, so a container that stopped unexpectedly has not cost you any recorded results.

---

### The analysis cannot reach the Test Runner

**Symptom:** The Observation Framework fails with a certificate verification error, or "Remote end closed connection without response".

**Cause:** `observation-config.ini` is pointing somewhere the Observation Framework cannot reach. It runs on the Host and must use HTTP on port 8000, **regardless of which mode the DUT used.**

**Action:** Confirm the file reads exactly:

	test_runner_url = http://localhost:8000/_wave/

An `https://` address or the wrong port both produce the errors above. Note that port 8000 must keep serving even for encrypted tests, because the analysis depends on it.

---

### A rebuild lost the HTTPS configuration

**Symptom:** HTTPS worked before a rebuild and fails afterwards.

**Cause:** A full rebuild replaces the repository directory, taking `config.json` and the `certs` directory with it.

**Action:** The build script backs both up and prints their location when it finishes. Restore them, then re-run `run_wave_admin.ps1` so the containers restart against the restored configuration. A plain `docker compose up` will not pick up a changed `config.json`.

Keep your own copy of the certificates and the edited `config.json` somewhere outside the repository directory as well.

---

### Name resolution is wrong despite correct entries

**Symptom:** The Host resolves the domain to the wrong address even though the hosts file appears correct.

**Cause:** Duplicate entries. The Windows hosts file is read top to bottom and the **first match wins**, so an older entry above the managed block overrides it.

**Action:** `run_wave_admin.ps1` detects conflicting entries, reports how many it found, and offers to comment them out. Answer **y**. It takes a one-time backup of the hosts file before changing anything. Then:

	ipconfig /flushdns
	ping web-platform.test

The address in the ping reply is what the Host will actually use. Timeouts are expected and harmless — only the address matters.

---

### A URL that looks right returns 404

**Symptom:** The Test Runner returns 404 for a URL that appears correct.

**Cause:** Almost always a typo in the path.

**Action:** Check for `_wave.index.html` where `_wave/index.html` was intended. A period instead of a slash produces a 404 from a perfectly healthy server.
