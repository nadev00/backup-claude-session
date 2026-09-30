---
description: Switch between saved Claude Code accounts (list / switch / add / remove)
argument-hint: "[<alias> | list | add <alias> | remove <alias> | rename <old> <new>]"
allowed-tools: Bash(/home/anhpn/.claude/ccswap/ccswap.sh:*)
---
Relay the output below to the user exactly as printed. If it reports a successful
swap ("Swapped to ..."), add a one-line reminder that they must exit this session
and relaunch using the exact command it prints (which keeps the current
conversation) for the swap to take effect. Do not run any other commands.

!`/home/anhpn/.claude/ccswap/ccswap.sh $ARGUMENTS 2>&1`
