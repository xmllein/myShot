#!/bin/bash

# Required parameters:
# @raycast.schemaVersion 1
# @raycast.title Delayed Capture
# @raycast.mode silent

# Optional parameters:
# @raycast.icon ⏱️
# @raycast.packageName myShot
# @raycast.description Start a myShot capture after a countdown (default from Preferences)
# @raycast.argument1 { "type": "text", "placeholder": "Seconds (optional)", "optional": true }

seconds="${1:-}"
if [[ -z "$seconds" ]]; then
  open "myshot://delayed"
elif [[ "$seconds" =~ ^[0-9]+$ ]]; then
  # myShot caps the delay at 60 seconds.
  open "myshot://delayed?seconds=${seconds}"
else
  echo "Enter the delay as a whole number of seconds"
  exit 1
fi
