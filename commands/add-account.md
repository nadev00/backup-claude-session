---
description: Print the steps to log a NEW Claude account into the ccswap store
argument-hint: "<alias> [email]"
allowed-tools: Bash(/home/anhpn/.claude/ccswap/ccswap.sh:*)
---
Show the steps below to the user so they can run them in their own terminal. Do NOT
run the login yourself — it needs a browser and an incognito window that only they
can drive.

!`/home/anhpn/.claude/ccswap/ccswap.sh login $ARGUMENTS 2>&1`
