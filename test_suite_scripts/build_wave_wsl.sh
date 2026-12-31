#!/usr/bin/env bash
set -Eeuo pipefail

USER_NAME="${1:-}"

if [[ -z "$USER_NAME" ]]; then
  echo "Usage: ./build_wave_wsl.sh <WindowsUsername>"
  exit 1
fi

BASE_DIR="/mnt/c/Users/$USER_NAME"
REPO_DIR="$BASE_DIR/dpctf-deploy"

# Set by the full-rebuild path when the config.json being deleted contained an
# "ssl" block, so the user can be told how to restore it once the build ends.
SAVED_SSL_CONFIG=""

DEFAULT_REF="staging"

detect_compose() {
  if docker compose version >/dev/null 2>&1; then
    COMPOSE_CMD=(docker compose)
  elif command -v docker-compose >/dev/null 2>&1; then
    COMPOSE_CMD=(docker-compose)
  else
    echo "ERROR: Docker Compose not found. Install 'docker compose' or 'docker-compose'."
    exit 1
  fi
}

run_compose() {
  "${COMPOSE_CMD[@]}" "$@"
}

prompt_yes_no() {
  local prompt="$1"
  local default="${2:-N}"
  local reply=""

  if [[ "$default" == "Y" ]]; then
    read -r -p "$prompt [Y/n]: " reply
    reply="${reply:-Y}"
  else
    read -r -p "$prompt [y/N]: " reply
    reply="${reply:-N}"
  fi

  [[ "$reply" =~ ^([Yy]|[Yy][Ee][Ss])$ ]]
}

# The guides live inside test_suite_scripts and the README tells users to read
# them while they build, so an open guide blocks the folder rename at the end
# of the build. Rather than failing a build that has already succeeded, the
# script explains what is holding the folder and waits for it to be closed.
print_scripts_lock_help() {
  local attempt="$1"
  echo ""
  echo "===================================="
  echo "PAUSED - a file in test_suite_scripts is open"
  echo "===================================="
  echo "The build itself has finished. This last step replaces:"
  echo "  $SCRIPTS_DST"
  echo "and something on Windows is holding that folder open."
  echo ""
  if (( attempt == 1 )); then
    echo "Usually it is a guide you have been reading from that folder:"
    echo "  WAVE_WSL_QuickStart_Guide.md  or  .pdf"
    echo "  WAVE_WSL_User_Guide.md        or  .pdf"
    echo ""
    echo "It can also be an Explorer window showing the folder, or another"
    echo "terminal whose current directory is inside it."
    echo ""
    echo "Close it and press Enter. You can reopen it immediately afterwards -"
    echo "the folder only needs to be free for a moment."
  else
    echo "Still held. Closing the document is often not enough - quit the"
    echo "application itself:"
    echo "  your PDF reader (Acrobat, Edge, Chrome) for the .pdf guides"
    echo "  your Markdown editor or viewer for the .md guides"
    echo ""
    echo "Skipping is harmless. The build is already finished, and the copy"
    echo "can be made later with a single command."
  fi
  echo ""
}

# Clears SCRIPTS_DST so the copy can proceed. Returns 0 when the destination is
# free, 1 when the user skipped or the folder could not be freed.
clear_scripts_dst() {
  local attempt=1
  local reply=""

  while [[ -d "$SCRIPTS_DST" ]]; do
    if mv "$SCRIPTS_DST" "$SCRIPTS_BAK" 2>/dev/null; then
      echo "Existing test_suite_scripts moved to:"
      echo "  $SCRIPTS_BAK"
      echo "Any local changes you need are in that folder."
      return 0
    fi

    print_scripts_lock_help "$attempt"

    if [[ ! -t 0 ]]; then
      echo "This is not an interactive session, so the script cannot wait."
      return 1
    fi

    if (( attempt >= 4 )); then
      echo "Still held after $attempt attempts - moving on."
      return 1
    fi

    read -r -p "Press Enter to retry, or type s to skip this step: " reply
    if [[ "$reply" =~ ^[Ss]$ ]]; then
      echo "Skipped at your request."
      return 1
    fi
    attempt=$((attempt + 1))
  done

  return 0
}

# A full rebuild has to remove dpctf-deploy. "rm -rf" on a folder Windows is
# holding fails PART WAY THROUGH, leaving a half-deleted repository and no
# clone. Renaming the folder first is atomic: it either succeeds or changes
# nothing, so a held file can be waited out with nothing damaged. The rename
# also means the deletion itself can no longer leave the repo path occupied.
clear_repo_dir() {
  local attempt=1
  local reply=""
  local staged="${REPO_DIR}_removing_$(date +%Y%m%d_%H%M%S)"

  while [[ -d "$REPO_DIR" ]]; do
    if mv "$REPO_DIR" "$staged" 2>/dev/null; then
      if ! rm -rf "$staged" 2>/dev/null; then
        echo ""
        echo "Note: the old copy could not be fully deleted and remains at:"
        echo "  $staged"
        echo "This does not affect the build. Delete it later at your leisure."
      fi
      return 0
    fi

    echo ""
    echo "===================================="
    echo "PAUSED - a file in dpctf-deploy is open"
    echo "===================================="
    echo "A full rebuild has to replace this folder, and something on Windows"
    echo "is holding it open:"
    echo "  $REPO_DIR"
    echo ""
    if (( attempt == 1 )); then
      echo "Often it is a guide opened from dpctf-deploy\\test_suite_scripts,"
      echo "an Explorer window showing the folder, or another terminal whose"
      echo "current directory is inside it."
      echo ""
      echo "Nothing has been changed yet, so there is no hurry."
    else
      echo "Still held. Closing the document is often not enough - quit the"
      echo "application itself:"
      echo "  your PDF reader (Acrobat, Edge, Chrome) for the .pdf guides"
      echo "  your Markdown editor or viewer for the .md guides"
    fi
    echo ""

    if [[ ! -t 0 ]]; then
      echo "This is not an interactive session, so the script cannot wait."
      return 1
    fi

    if (( attempt >= 4 )); then
      echo "Still held after $attempt attempts."
      return 1
    fi

    read -r -p "Press Enter to retry, or type q to quit the build: " reply
    if [[ "$reply" =~ ^[Qq]$ ]]; then
      return 1
    fi
    attempt=$((attempt + 1))
  done

  return 0
}

echo ""
echo "=== WAVE Test Suite Build Script ==="
echo ""

if [[ ! -d "$BASE_DIR" ]]; then
  echo "ERROR: Windows user folder not found: $BASE_DIR"
  exit 1
fi

if ! command -v git >/dev/null 2>&1; then
  echo "ERROR: git is not installed."
  exit 1
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: docker is not installed."
  exit 1
fi

detect_compose

echo "Repository reference:"
echo "  REF=\"$DEFAULT_REF\"   (branch name or release tag)"
echo ""
echo "These scripts build the Windows/WSL2 automation path, which lives on the"
echo "'$DEFAULT_REF' branch. Press Enter to accept '$DEFAULT_REF', or enter a"
echo "different branch or a release tag."
echo ""

read -r -p "Enter branch or tag [$DEFAULT_REF]: " REF
REF="${REF:-$DEFAULT_REF}"

if [[ "$REF" != "$DEFAULT_REF" ]]; then
  echo ""
  echo "WARNING: '$REF' is not the '$DEFAULT_REF' branch."
  echo ""
  echo "These automation scripts are developed and validated against"
  echo "'$DEFAULT_REF', which is where Windows/WSL2 users are directed. Other"
  echo "branches and release tags may not contain the files or build steps that"
  echo "these scripts expect, so the build may fail or produce an untested setup."
  echo ""
  echo "For a manual Windows/WSL2 build, follow the instructions at:"
  echo "  https://github.com/cta-wave/dpctf-deploy/blob/staging/Final_Instructions_WSL2_20241220.md"
  echo ""
  if ! prompt_yes_no "Continue anyway using '$REF'?" "N"; then
    echo "Build cancelled."
    exit 0
  fi
fi

echo ""
echo "Using:"
echo "  REF=\"$REF\""

# Build type prompt
echo ""
echo "Build type:"
echo "  1 = Full rebuild — fresh clone, clean start"
echo "      Use for: major version changes, corrupted state, or first-time build"
echo "  2 = Incremental update — update existing repo, skips unchanged content"
echo "      Use for: minor updates, new tests or content added"
echo ""

if [[ -d "$REPO_DIR" ]]; then
  read -r -p "Select build type [1]: " BUILD_TYPE
  BUILD_TYPE="${BUILD_TYPE:-1}"
else
  echo "No existing dpctf-deploy found — full rebuild required."
  BUILD_TYPE="1"
fi

echo ""

cd "$BASE_DIR"

if [[ "$BUILD_TYPE" == "1" ]]; then

  # --- Full rebuild ---
  if [[ -d "$REPO_DIR" ]]; then
    echo "Stopping any running Docker containers..."
    (cd "$REPO_DIR" && run_compose down 2>/dev/null || true)

    DATE="$(date +%Y%m%d_%H%M%S)"
    BACKUP_DIR="${REPO_DIR}_$DATE"
    echo "Backing up recordings and results to dpctf-deploy_$DATE..."
    mkdir -p "$BACKUP_DIR"
    cp -r "$REPO_DIR/test_recordings" "$BACKUP_DIR/" 2>/dev/null || true
    cp -r "$REPO_DIR/results" "$BACKUP_DIR/" 2>/dev/null || true
    cp -r "$REPO_DIR/observation_results" "$BACKUP_DIR/" 2>/dev/null || true

    # A full rebuild deletes the repository directory, which takes config.json
    # and observation-config.ini with it. config.json is tracked in the
    # repository, so the fresh clone restores the default copy and any "ssl"
    # block added for HTTPS testing is lost. Keep both files and note whether
    # an ssl block was present so the user can be told after the build.
    cp "$REPO_DIR/config.json" "$BACKUP_DIR/" 2>/dev/null || true
    cp "$REPO_DIR/observation-config.ini" "$BACKUP_DIR/" 2>/dev/null || true
    if grep -q '"ssl"' "$REPO_DIR/config.json" 2>/dev/null; then
      SAVED_SSL_CONFIG="$BACKUP_DIR/config.json"
    fi

    echo "Note: Prior recordings, results, observation results, config.json and"
    echo "      observation-config.ini are in dpctf-deploy_$DATE"
    echo "Removing existing dpctf-deploy..."
    if ! clear_repo_dir; then
      echo ""
      echo "===================================="
      echo "BUILD STOPPED - nothing was changed"
      echo "===================================="
      echo "Your existing dpctf-deploy is intact and the containers were"
      echo "stopped but not removed. Close whatever is holding the folder"
      echo "and run this script again."
      echo ""
      echo "Your recordings, results and config.json were already copied to:"
      echo "  $BACKUP_DIR"
      echo "That copy is harmless and can be deleted if you prefer."
      echo ""
      exit 1
    fi
  fi

  echo ""
  echo "Cloning repository..."
  git clone https://github.com/cta-wave/dpctf-deploy.git

  cd "$REPO_DIR"

  echo ""
  echo "Checking out $REF"
  git checkout "$REF"

else

  # --- Incremental update ---
  if [[ ! -d "$REPO_DIR" ]]; then
    echo "No existing dpctf-deploy found — falling back to full rebuild..."
    BUILD_TYPE="1"

    echo ""
    echo "Cloning repository..."
    git clone https://github.com/cta-wave/dpctf-deploy.git

    cd "$REPO_DIR"

    echo ""
    echo "Checking out $REF"
    git checkout "$REF"

  else
    echo "Stopping any running Docker containers..."
    (cd "$REPO_DIR" && run_compose down 2>/dev/null || true)

    cd "$REPO_DIR"

    echo ""
    echo "Updating repository..."
    git fetch --tags --force origin

    echo ""
    echo "Checking out $REF"
    git checkout "$REF"

    # Pull only when REF names a remote branch. A release tag is a fixed
    # commit, and "git pull" in detached HEAD would fail.
    if git show-ref --verify --quiet "refs/remotes/origin/$REF"; then
      git pull origin "$REF" 2>/dev/null || true
    fi
  fi

fi

# --- Both paths converge here ---

# Detect build system: Makefile (4.0+) or build.sh (3.x)
if [[ -f "$REPO_DIR/Makefile" ]]; then
  BUILD_SYSTEM="make"
  echo ""
  echo "Detected Makefile — using make build system (4.0+)"

  if ! command -v make >/dev/null 2>&1; then
    echo "make not found. Installing..."
    sudo apt install make -y
  fi
else
  BUILD_SYSTEM="shell"
  echo ""
  echo "No Makefile found — using build.sh (3.x)"
fi

echo ""
echo "Building image..."
if [[ "$BUILD_SYSTEM" == "make" ]]; then
  # Pass the same ref to the tests and runner repositories so all three land
  # on matching code. Previously a release tag was applied only to
  # dpctf-deploy while the sub-repositories stayed on the branch head.
  TESTS_BRANCH="$REF" RUNNER_BRANCH="$REF" make import-runner
  TESTS_BRANCH="$REF" RUNNER_BRANCH="$REF" make import-tests
  TESTS_BRANCH="$REF" RUNNER_BRANCH="$REF" make build
else
  chmod +x build.sh
  ./build.sh
fi

echo ""
if [[ "$BUILD_SYSTEM" == "make" ]]; then
  echo "Importing test content — this may take a long time..."
  make import-content
else
  echo "Importing test content — this may take a long time..."
  chmod +x import.sh
  ./import.sh
fi

echo ""
echo "CTA WAVE Test Suite usage requires agreement to the EULA."
echo "Review the EULA here:"
echo "https://github.com/cta-wave/dpctf-deploy/?tab=readme-ov-file#agree-to-the-eula"
echo ""

if grep -q 'AGREE_EULA:.*"yes"' docker-compose.yml 2>/dev/null; then
  echo "AGREE_EULA is already set to yes in docker-compose.yml — EULA previously accepted."
else
  if ! prompt_yes_no "Have you reviewed and agreed to the EULA?" "N"; then
    echo ""
    echo "ERROR: You must agree to the EULA before running the WAVE Test Suite."
    echo "Re-run this script and accept the EULA to continue."
    exit 1
  fi
  if grep -q 'AGREE_EULA:' docker-compose.yml; then
    sed -i 's/AGREE_EULA:.*/AGREE_EULA: "yes"/' docker-compose.yml
    echo "Updated docker-compose.yml: AGREE_EULA=\"yes\""
  else
    echo "WARNING: AGREE_EULA entry not found in docker-compose.yml. Set it manually if needed."
  fi
fi

echo ""
if [[ "$BUILD_TYPE" == "1" ]]; then
  echo "Cleaning previous DPCTF Docker state..."
  echo "WARNING: This will remove existing DPCTF Docker containers and named volumes,"
  echo "including any persisted test session data. Test recordings in test_recordings/"
  echo "are not affected."
  run_compose down -v 2>/dev/null || true
  docker rm -f dpctf 2>/dev/null || true

  echo ""
  echo "Optional cleanup:"
  echo "Running 'docker volume prune' removes ALL unused Docker volumes on this system,"
  echo "including volumes from other projects."
  if prompt_yes_no "Run docker volume prune now?" "N"; then
    docker volume prune -f
  else
    echo "Skipping docker volume prune."
  fi
else
  echo "Stopping containers for restart (session data preserved)..."
  run_compose down 2>/dev/null || true
  docker rm -f dpctf 2>/dev/null || true
fi

echo ""
echo "Starting docker containers"
run_compose up -d --force-recreate

echo ""
echo "Checking container status"
docker ps --format '{{.Names}}' | grep -q '^dpctf$' || echo "WARNING: dpctf container not found running"

echo ""
echo "Building Device Observation Framework (DOF) image..."

# Detect expected DOF version from analyse-recording.sh
DOF_VERSION=""
if [[ -f "$REPO_DIR/analyse-recording.sh" ]]; then
  DOF_VERSION="$(grep -o 'dpctf-dof:[^ "]*' "$REPO_DIR/analyse-recording.sh" | head -1 | cut -d: -f2 || true)"
fi

if [[ -n "$DOF_VERSION" ]]; then
  echo "Detected expected DOF version: $DOF_VERSION"
fi

if [[ -z "$DOF_VERSION" ]]; then
  echo "WARNING: Could not detect the required DOF version from analyse-recording.sh."
  echo "DOF image was not built during this step."
  echo "It will be built automatically (with a prompt) the first time you run analyse_wave_recordings.sh,"
  echo "or you can rebuild it yourself:"
  echo "  cd $REPO_DIR && ./build-dof.sh --reload-dof"
elif [[ -f "$REPO_DIR/Dockerfile.dof" ]]; then
  # dof-rev is declared in Dockerfile.dof immediately above its "git clone" of
  # the Observation Framework, purely so a changing value invalidates Docker's
  # layer cache and the clone re-runs. Upstream's build-dof.sh passes it for
  # --reload-dof; pass it always.
  #
  # Without it, Docker reuses the cached clone layer. That is harmless while
  # Dockerfile.dof checks out a fixed tag, but silently builds stale code the
  # moment the ref is a branch -- the same failure as import-tests.sh serving a
  # stale local clone, where an upstream fix appeared not to have worked.
  docker build \
    --build-arg dof-rev="$(date +%Y%m%d%H%M%S)" \
    --file "$REPO_DIR/Dockerfile.dof" \
    -t "dpctf-dof:$DOF_VERSION" \
    "$REPO_DIR"
  echo "DOF image built: dpctf-dof:$DOF_VERSION"
else
  echo "WARNING: Dockerfile.dof not found. DOF image not built."
  echo "Run: cd $REPO_DIR && ./build-dof.sh --reload-dof"
fi

echo ""
echo "Creating test recording folders..."
mkdir -p "$REPO_DIR/test_recordings"
mkdir -p "$REPO_DIR/test_recordings_backups"

echo ""
echo "Fetching test_suite_scripts..."
SCRIPTS_SRC="$REPO_DIR/test_suite_scripts"
SCRIPTS_DST="$BASE_DIR/test_suite_scripts"

if [[ ! -d "$SCRIPTS_SRC" ]]; then
  echo "ERROR: Source folder not found:"
  echo "  $SCRIPTS_SRC"
  exit 1
fi

# An existing folder is moved aside rather than deleted, so local changes are
# recoverable. This also guarantees the destination does not exist before the
# copy: "cp -r src dst" copies INTO dst when dst already exists, which silently
# produces test_suite_scripts/test_suite_scripts instead of replacing it.
SCRIPTS_BAK="${SCRIPTS_DST}_$(date +%Y%m%d_%H%M%S)"
SCRIPTS_SKIPPED=0

# An unchanged folder needs no replacing, which is the common case on a rebuild
# where the scripts have not moved. This avoids the open-file problem entirely.
if [[ -d "$SCRIPTS_DST" ]] && diff -r -q "$SCRIPTS_SRC" "$SCRIPTS_DST" >/dev/null 2>&1; then
  echo "test_suite_scripts already matches the repo copy - left as it is."
elif clear_scripts_dst; then
  cp -r "$SCRIPTS_SRC" "$SCRIPTS_DST"

  if [[ -d "$SCRIPTS_DST/test_suite_scripts" ]]; then
    echo ""
    echo "ERROR: test_suite_scripts was nested inside itself:"
    echo "  $SCRIPTS_DST/test_suite_scripts"
    echo "Remove the inner folder and re-run."
    exit 1
  fi

  if [[ ! -f "$SCRIPTS_DST/run_wave_admin.ps1" ]]; then
    echo ""
    echo "ERROR: run_wave_admin.ps1 is missing from:"
    echo "  $SCRIPTS_DST"
    exit 1
  fi
else
  # The build is complete and correct; only this convenience copy was skipped.
  # Failing here would throw away a good build, so it is reported instead.
  SCRIPTS_SKIPPED=1
  echo ""
  echo "The build is complete. Only the copy of test_suite_scripts into your"
  echo "home folder was skipped - nothing else was affected."
fi

echo "Created: $REPO_DIR/test_recordings"
echo "Created: $REPO_DIR/test_recordings_backups"
echo "Created: $SCRIPTS_DST"

echo ""
echo "===================================="
echo "BUILD COMPLETE"
echo "===================================="

if (( SCRIPTS_SKIPPED == 1 )); then
  echo ""
  echo "===================================="
  echo "ONE STEP LEFT - test_suite_scripts"
  echo "===================================="
  echo "Close whatever was holding the folder, then run this single command."
  echo "There is no need to run the build again:"
  echo ""
  echo "  rm -rf \"$SCRIPTS_DST\" && cp -r \"$SCRIPTS_SRC\" \"$SCRIPTS_DST\""
  echo ""
fi

if [[ -n "$SAVED_SSL_CONFIG" ]]; then
  echo ""
  echo "===================================="
  echo "ACTION REQUIRED - HTTPS configuration"
  echo "===================================="
  echo "Your previous config.json contained an \"ssl\" block for HTTPS testing."
  echo "The rebuild replaced config.json with the repository copy, which does"
  echo "not include it. Until you restore it, the Test Runner will use the"
  echo "certificates bundled with the test suite, signed by a different"
  echo "certificate authority than your own - so a browser that trusted your"
  echo "certificate will report a certificate error."
  echo ""
  echo "Your previous file:"
  echo "  $SAVED_SSL_CONFIG"
  echo ""
  echo "To restore it, copy the \"ssl\" section from that file into:"
  echo "  $REPO_DIR/config.json"
  echo "then re-run run_wave_admin.ps1."
  echo "===================================="
fi
echo ""
echo "You can now verify that the Test Runner is running."
echo ""
echo "Next step:"
echo "Run the PowerShell script as Administrator to:"
echo "  - Select 1-device or 2-device testing"
echo "  - Configure HTTP or HTTPS access"
echo "  - Configure host IP or domain usage"
echo "  - Create observation-config.ini only if required for 2-device testing"
echo ""
