#!/bin/bash

# Script to check for unreplied GitHub issues
# Usage: ./check_unreplied_issues.sh [github_username]

USERNAME="${1:-dhananjaypai08}"
DAYS_BACK="${2:-30}"

echo "Checking unreplied issues for GitHub user: $USERNAME"
echo "Looking back $DAYS_BACK days"
echo "=========================================="
echo ""

# Check if gh is authenticated
if ! gh auth status &>/dev/null; then
    echo "ERROR: GitHub CLI is not authenticated."
    echo "Please run: gh auth login"
    exit 1
fi

# Get all repositories for the user
echo "Fetching repositories..."
REPOS=$(gh repo list "$USERNAME" --limit 100 --json nameWithOwner --jq '.[].nameWithOwner')

if [ -z "$REPOS" ]; then
    echo "No repositories found for user $USERNAME"
    exit 0
fi

# Calculate date threshold
DATE_THRESHOLD=$(date -d "$DAYS_BACK days ago" +%Y-%m-%d 2>/dev/null || date -v-${DAYS_BACK}d +%Y-%m-%d)

echo "Found repositories. Checking for unreplied issues..."
echo ""

FOUND_UNREPLIED=0

# Check each repository for issues
for REPO in $REPOS; do
    echo "Checking repository: $REPO"

    # Get open issues
    ISSUES=$(gh issue list --repo "$REPO" --state open --json number,title,author,createdAt,comments,url --limit 50)

    if [ "$ISSUES" = "[]" ]; then
        echo "  No open issues"
        continue
    fi

    # Process each issue
    echo "$ISSUES" | jq -r '.[] | @json' | while read -r ISSUE; do
        ISSUE_NUMBER=$(echo "$ISSUE" | jq -r '.number')
        ISSUE_TITLE=$(echo "$ISSUE" | jq -r '.title')
        ISSUE_AUTHOR=$(echo "$ISSUE" | jq -r '.author.login')
        ISSUE_DATE=$(echo "$ISSUE" | jq -r '.createdAt' | cut -d'T' -f1)
        ISSUE_URL=$(echo "$ISSUE" | jq -r '.url')
        COMMENT_COUNT=$(echo "$ISSUE" | jq -r '.comments | length')

        # Skip if author is the repo owner
        if [ "$ISSUE_AUTHOR" = "$USERNAME" ]; then
            continue
        fi

        # Check if issue is recent
        if [[ "$ISSUE_DATE" < "$DATE_THRESHOLD" ]]; then
            continue
        fi

        # Check if there are any comments from the repo owner
        HAS_OWNER_REPLY=false
        if [ "$COMMENT_COUNT" -gt 0 ]; then
            COMMENTS=$(gh issue view "$ISSUE_NUMBER" --repo "$REPO" --json comments --jq '.comments[] | .author.login')
            if echo "$COMMENTS" | grep -q "^$USERNAME$"; then
                HAS_OWNER_REPLY=true
            fi
        fi

        # If no reply from owner, this is an unreplied issue
        if [ "$HAS_OWNER_REPLY" = false ]; then
            FOUND_UNREPLIED=1
            echo ""
            echo "  ⚠️  UNREPLIED ISSUE FOUND"
            echo "  Issue #$ISSUE_NUMBER: $ISSUE_TITLE"
            echo "  Author: $ISSUE_AUTHOR"
            echo "  Created: $ISSUE_DATE"
            echo "  URL: $ISSUE_URL"
            echo "  Comments: $COMMENT_COUNT"
            echo ""
            echo "  --- Issue Details ---"
            gh issue view "$ISSUE_NUMBER" --repo "$REPO" --json body --jq '.body' | head -20
            echo ""
            echo "  ---------------------"
        fi
    done

    echo ""
done

if [ "$FOUND_UNREPLIED" -eq 0 ]; then
    echo "✓ No unreplied issues found in the last $DAYS_BACK days!"
fi

echo ""
echo "Check complete!"
