#!/bin/bash

# Fetch unreplied issues from GitHub repositories
USERNAME="dhananjaypai08"
DAYS_BACK=30

echo "Fetching repositories for $USERNAME..."
REPOS=$(curl -s "https://api.github.com/users/$USERNAME/repos?sort=updated&per_page=50" | jq -r '.[].full_name')

echo "Checking for open issues in repositories..."
echo ""

DATE_THRESHOLD=$(date -d "$DAYS_BACK days ago" +%Y-%m-%d 2>/dev/null || date -v-${DAYS_BACK}d +%Y-%m-%d)

FOUND_UNREPLIED=0

for REPO in $REPOS; do
    ISSUES=$(curl -s "https://api.github.com/repos/$REPO/issues?state=open&per_page=20")

    # Check if there are issues
    ISSUE_COUNT=$(echo "$ISSUES" | jq '. | length')

    if [ "$ISSUE_COUNT" -eq 0 ]; then
        continue
    fi

    echo "Repository: $REPO"

    # Process each issue
    for i in $(seq 0 $(($ISSUE_COUNT - 1))); do
        ISSUE=$(echo "$ISSUES" | jq ".[$i]")

        # Skip pull requests (they show up in issues API)
        HAS_PR=$(echo "$ISSUE" | jq -r '.pull_request')
        if [ "$HAS_PR" != "null" ]; then
            continue
        fi

        ISSUE_NUMBER=$(echo "$ISSUE" | jq -r '.number')
        ISSUE_TITLE=$(echo "$ISSUE" | jq -r '.title')
        ISSUE_AUTHOR=$(echo "$ISSUE" | jq -r '.user.login')
        ISSUE_DATE=$(echo "$ISSUE" | jq -r '.created_at' | cut -d'T' -f1)
        ISSUE_URL=$(echo "$ISSUE" | jq -r '.html_url')
        COMMENT_COUNT=$(echo "$ISSUE" | jq -r '.comments')

        # Skip if author is the repo owner
        if [ "$ISSUE_AUTHOR" = "$USERNAME" ]; then
            continue
        fi

        # Check if issue is recent
        if [[ "$ISSUE_DATE" < "$DATE_THRESHOLD" ]]; then
            continue
        fi

        # Check if there are comments from the repo owner
        HAS_OWNER_REPLY=false
        if [ "$COMMENT_COUNT" -gt 0 ]; then
            COMMENTS=$(curl -s "https://api.github.com/repos/$REPO/issues/$ISSUE_NUMBER/comments")
            OWNER_COMMENTS=$(echo "$COMMENTS" | jq -r ".[] | select(.user.login == \"$USERNAME\") | .user.login")

            if [ ! -z "$OWNER_COMMENTS" ]; then
                HAS_OWNER_REPLY=true
            fi
        fi

        # If no reply from owner, this is an unreplied issue
        if [ "$HAS_OWNER_REPLY" = false ]; then
            FOUND_UNREPLIED=1
            echo ""
            echo "  ⚠️  UNREPLIED ISSUE"
            echo "  Issue #$ISSUE_NUMBER: $ISSUE_TITLE"
            echo "  Author: $ISSUE_AUTHOR"
            echo "  Created: $ISSUE_DATE"
            echo "  URL: $ISSUE_URL"
            echo "  Comments: $COMMENT_COUNT"
            echo ""

            # Get issue body
            BODY=$(echo "$ISSUE" | jq -r '.body' | head -20)
            echo "  Description:"
            echo "$BODY" | sed 's/^/    /'
            echo ""

            # Get recent comments
            if [ "$COMMENT_COUNT" -gt 0 ]; then
                echo "  Recent comments:"
                COMMENTS=$(curl -s "https://api.github.com/repos/$REPO/issues/$ISSUE_NUMBER/comments")
                echo "$COMMENTS" | jq -r '.[] | "    - \(.user.login) (\(.created_at | split("T")[0])): \(.body)"' | head -10
                echo ""
            fi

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
