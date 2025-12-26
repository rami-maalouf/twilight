# NFC Interaction & Data Flow Explanation

This document details how the application interacts with NFC tags, specifically covering the writing process, scanning process, and the handling of the `/profile` route.

## Overview

There are two distinct ways the app interacts with NFC tags:
1.  **Deep Linking (Profile Configuration)**: Writing a Profile URL to a tag to share or open a specific profile.
2.  **Blocking Strategy (Focus Mode)**: Using a tag as a physical key to start or stop a blocking session.

---

## 1. The Deep Linking Flow (`/profile` route)

This flow is intended to allow users to scan a tag and immediately view or import a specific Blocked Profile.

### A. Writing the Tag
**Location:** `BlockedProfileView.swift`
When you tap "Write to NFC Tag" in the profile menu:
1.  **Generation:** `BlockedProfiles.getProfileDeepLink(profile)` generates a URL in the format:
    ```
    https://twilight.orbitlabs.studio/profile/<PROFILE_UUID>
    ```
2.  **Writing:** `NFCWriter.writeURL(url)` is called.
    *   It starts an `NFCTagReaderSession`.
    *   It formats the URL into an **NDEF URI Payload**.
    *   It writes this payload to the NFC tag.

### B. Scanning the Tag
**Location:** `NFCScannerUtil.swift` & `twilightApp.swift`
When a user scans this tag (either background scan on iPhone XS+ or active scan in app):
1.  **Detection:** The system detects the NDEF tag with the `https://twilight.orbitlabs.studio` domain.
2.  **Launch:** The app is launched (or brought to foreground) via a Universal Link.
3.  **Handler:** `twilightApp.swift` receives the URL via `.onOpenURL` or `.onContinueUserActivity`.
    ```swift
    private func handleUniversalLink(_ url: URL) {
        navigationManager.handleLink(url)
    }
    ```

### C. The Route Handling (The "What happens in there?" part)
**Location:** `NavigationManager.swift`
The `NavigationManager` parses the URL:
1.  It splits the path: `/profile/<UUID>`.
2.  It identifies the scheme `profile`.
3.  It updates its state:
    ```swift
    self.profileId = String(profileId) // The UUID from the URL
    ```

### 🚨 Current Issue: The Missing Link
**Observation:** While `NavigationManager` successfully parses the URL and updates `profileId`, **no View in the current codebase appears to observe this change.**
*   `HomeView` and `SleepDashboardView` do not have logic to present the `BlockedProfileView` when `navigationManager.profileId` changes.
*   **Result:** Currently, scanning a profile tag will open the app, but it will **stay on the dashboard** instead of navigating to the specific profile page. This appears to be a regression or incomplete feature implementation.

---

## 2. The Blocking Strategy Flow

This flow is what allows a user to "Tap to Wake Up" or "Tap to Sleep". It operates independently of the deep link system described above.

**Location:** `NFCBlockingStrategy.swift`

### Logic
1.  **Activation:** When a user selects "NFC Tags" as their blocking strategy.
2.  **Scanning:** The app calls `nfcScanner.scan(profileName: ...)`.
3.  **Matching:**
    *   The scanner returns an `NFCResult` containing either the **URL** (if written) or the **Unique Tag ID**.
    *   The strategy compares this scanned data with the session's stored tag.
4.  **Action:**
    *   **Start:** `BlockedProfileSession.createSession` is called to begin blocking.
    *   **Stop:** If the tag matches, `session.endSession()` is called to lift restrictions.

### How it relates to the `/profile` route
*   The `NFCBlockingStrategy` is capable of reading the *Deep Link* URL (`https://twilight.orbitlabs.studio/profile/...`) and using it as a unique identifier for the tag.
*   However, it does **not** trigger navigation to the Profile View. It simply uses the string value of the URL to verify "Yes, this is the correct tag" to unlock the phone.

---

## Summary

*   **Written Data:** A standard HTTPS URL (`https://twilight.orbitlabs.studio/profile/<ID>`).
*   **Scanned Action:** Opens the app via Universal Links.
*   **Route Result:** The app parses the ID into `NavigationManager`, but **the UI does not currrently react to it**.

---

## 3. The Backend & Web Requirements

You asked: *"Do we need a back-end? What needs to be in there?"*

The answer depends on what you want the NFC tag to *do*.

### Scenario A: Personal Use Only (Current State)
If I write a tag for *myself* to use on *my* phone (with data already on my phone):
*   **Minimal Backend Needed:** You only need a **Static Web Server** (your React App).
*   **Why:** For the iPhone to open the app instead of Safari when scanning `https://twilight.orbitlabs.studio/profile/...`, the domain must prove ownership.
*   **Requirement:** An **Apple App Site Association (AASA)** file.
    *   **File Path:** `https://twilight.orbitlabs.studio/.well-known/apple-app-site-association`
    *   **Content:** JSON mapping paths to your App ID.

### Scenario B: Sharing Profiles (Ideal State)
If I want to write my "Sleep Profile" to a tag and give it to *you* to scan:
*   **Full Backend Needed:** Yes.
*   **Why:** Your phone doesn't have the profile data UUID that is written on the tag.
*   **The Flow:**
    1.  **Write:** App sends Profile Data to Backend API -> Backend returns a public `ID`. App writes `https://twilight.orbitlabs.studio/profile/<ID>` to tag.
    2.  **Scan:** You scan the tag -> App opens -> App calls `GET /api/profiles/<ID>` -> App saves data locally.

### Scenario C: Uninstalled Users (Fallback)
If someone scans the tag but *doesn't* have the app:
*   **Web Page Needed:** The URL `https://twilight.orbitlabs.studio/profile/<ID>` will open in Safari.
*   **React App Role:**
    *   It should render a landing page for that route.
    *   "Download Twilight to use this Focus Profile."
    *   If you have a web-version, it could show the profile details.

---

## 4. How to make your Apple App Site Association (AASA) File

To enable the app to open instead of Safari, hosting this file is the **only** requirement for your React app.

### Step 1: Create the JSON File
Create a file named `apple-app-site-association` (no extension) in your React app's public folder (e.g., `public/apple-app-site-association` or `public/.well-known/apple-app-site-association`).

**Your Specific JSON (Based on your project settings):**
```json
{
  "applinks": {
    "apps": [],
    "details": [
      {
        "appID": "3V2UU7RRK9.studio.orbitlabs.twilight",
        "paths": [ "/profile/*"]
      }
    ]
  }
}
```
*   **Team ID:** `3V2UU7RRK9` (Found in your project settings)
*   **Bundle ID:** `studio.orbitlabs.twilight`

### Step 2: Hosting Requirements
1.  **HTTPS:** The file **must** be served over HTTPS.
2.  **Content-Type:** It must be served with `Content-Type: application/json`.
3.  **Path:** It must be accessible at `https://twilight.orbitlabs.studio/.well-known/apple-app-site-association`.

### Step 3: Verification
Once deployed, you can verify it by:
1.  Uninstalling the app on your phone.
2.  Re-installing it (iOS checks for this file *only* on install/update).
3.  Scanning your NFC tag. It should now prompt to open "Twilight" directly.
