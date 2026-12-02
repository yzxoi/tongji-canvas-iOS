#!/usr/bin/env python3
"""Reconcile the build for a GitHub release and optionally submit it for beta review."""

import json
import os
from pathlib import Path
import plistlib
import subprocess
import sys
import time
from zipfile import ZipFile


ROOT = Path(os.environ["RUNNER_TEMP"]) / "testflight"
VERSION = os.environ["RELEASE_VERSION"]
BUILD = os.environ["RELEASE_BUILD"]
BUNDLE = os.environ["IOS_BUNDLE_ID"]
GROUP = os.environ.get("TESTFLIGHT_EXTERNAL_GROUP_ID", "")


def asc(*args, missing_review=False):
    result = subprocess.run(
        [str(ROOT / "asc"), *args], cwd=ROOT, text=True, capture_output=True, check=False,
    )
    if result.returncode:
        if missing_review and (
            "NOT_FOUND" in result.stderr or "HTTP 404" in result.stderr
            or (result.returncode == 4 and "no beta app review submission found for build" in result.stderr)
        ):
            return {"data": None}
        raise RuntimeError(f"ASC {' '.join(args[:2])} failed: {result.stderr.strip()}")
    return json.loads(result.stdout or "{}")


def one_or_none(records, description):
    if len(records) > 1:
        raise ValueError(f"Ambiguous {description} in App Store Connect.")
    return records[0] if records else None


def find_build(app):
    return one_or_none(asc(
        "builds", "list", "--app", app, "--platform", "IOS", "--version", VERSION,
        "--build-number", BUILD, "--processing-state", "all",
    )["data"], "iOS build")


def check_group(app):
    if GROUP:
        groups = asc("testflight", "groups", "list", "--app", app, "--external", "--paginate")["data"]
        if not any(group["id"] == GROUP for group in groups):
            raise ValueError("TESTFLIGHT_EXTERNAL_GROUP_ID must identify an external group for this app.")


def prepare():
    app = one_or_none(asc("apps", "list", "--bundle-id", BUNDLE)["data"], "app record")
    if app is None:
        raise ValueError(f"Create an App Store Connect app record for {BUNDLE}, or grant this API key access.")
    app_id = app["id"]
    check_group(app_id)
    needs_upload = False
    if find_build(app_id) is None:
        uploads = asc(
            "builds", "uploads", "list", "--app", app_id, "--platform", "IOS",
            "--cf-bundle-short-version", VERSION, "--cf-bundle-version", BUILD, "--paginate",
        )["data"]
        if uploads and not any(item["attributes"].get("uploadedDate") for item in uploads):
            raise ValueError("Apple has an incomplete upload for this build. Resolve it in App Store Connect before retrying.")
        needs_upload = not uploads

    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
        output.write(f"app_id={app_id}\nneeds_upload={str(needs_upload).lower()}\n")


def signed_ipa():
    packages = list((ROOT / "export").glob("*.ipa"))
    if len(packages) != 1:
        raise ValueError("Expected one exported IPA.")
    with ZipFile(packages[0]) as package:
        info = plistlib.loads(package.read("Payload/TongJiCanvas.app/Info.plist"))
    if (
        info["CFBundleIdentifier"], info["CFBundleShortVersionString"], info["CFBundleVersion"],
    ) != (BUNDLE, VERSION, BUILD):
        raise ValueError("The signed IPA does not match the published tag and build settings.")
    return packages[0]


def wait_for_build(app):
    deadline = time.monotonic() + 20 * 60
    while time.monotonic() < deadline:
        build = find_build(app)
        if build:
            attributes = build["attributes"]
            state = attributes["processingState"]
            if attributes.get("expired") or state in {"FAILED", "INVALID"}:
                raise ValueError(f"Apple build expired or failed processing ({state}). Check App Store Connect.")
            if state == "VALID":
                return build["id"]
        time.sleep(30)
    raise TimeoutError("Apple is still processing the upload. Rerun this tag to resume.")


def review_state(build_id):
    result = asc("builds", "beta-app-review-submission", "view", "--build-id", build_id, missing_review=True)
    return (result["data"] or {}).get("attributes", {}).get("betaReviewState")


def report(message):
    print(message, flush=True)
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
        summary.write(message + "\n\n")


def publish():
    app = os.environ["APP_ID"]
    if os.environ["NEEDS_UPLOAD"] == "true":
        asc("builds", "upload", "--app", app, "--ipa", str(signed_ipa()), "--platform", "IOS",
            "--version", VERSION, "--build-number", BUILD)
        report(f"Apple upload accepted for **{VERSION} ({BUILD})**.")
    else:
        report(f"Resuming the existing Apple upload for **{VERSION} ({BUILD})**.")

    build = wait_for_build(app)
    report(f"Apple processing: **VALID**. [Build in App Store Connect](https://appstoreconnect.apple.com/apps/{app}/testflight/ios/{build}).")
    if not GROUP:
        report("Beta App Review: configure an external TestFlight group to submit this build.")
        return

    check_group(app)
    state = review_state(build)
    if state == "REJECTED":
        raise ValueError("Apple rejected this beta review. Resolve the review in App Store Connect before retrying.")
    if state in {"WAITING_FOR_REVIEW", "IN_REVIEW", "APPROVED"}:
        memberships = asc("builds", "groups", "list", "--build-id", build)
        if (
            memberships.get("complete") is not True
            or memberships.get("appId") != app
            or memberships.get("buildId") != build
        ):
            raise ValueError("Could not verify the existing TestFlight group assignments.")
        if not any(group["id"] == GROUP for group in memberships["groups"]):
            asc("builds", "add-groups", "--build-id", build, "--group", GROUP)
    elif state is None:
        notes = f"Version {VERSION} (build {BUILD}). Changes: {os.environ['RELEASE_URL']}"
        asc("publish", "testflight", "--app", app, "--build-id", build, "--group", GROUP,
            "--test-notes", notes, "--locale", "en-US", "--submit", "--confirm")
        state = review_state(build) or "Submitted"
    else:
        raise ValueError(f"Unexpected Beta App Review state: {state}. Check App Store Connect.")
    report(f"Beta App Review: **{state}**.")
    if state == "REJECTED":
        raise ValueError("Apple rejected this beta review. Check App Store Connect.")


if __name__ == "__main__":
    if sys.argv[1:] == ["prepare"]:
        prepare()
    elif sys.argv[1:] == ["publish"]:
        publish()
    else:
        raise SystemExit("Usage: testflight.py prepare|publish")
