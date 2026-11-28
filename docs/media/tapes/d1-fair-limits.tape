# D1 Fair limits by plan (RL-03, RL-08, RL-25; ADR-0099 §2): a new key of
# free-co-mobile (free plan: 10/s, burst 20) reaches 429 with Retry-After,
# RateLimit and RateLimit-Policy (q=10); a new key of pro-co-mobile (pro
# plan: 100/s) keeps getting 200 (q=100). Both run on top of the demo's
# base load. --policy consumer-plan prints only the plan's items of the two
# headers, so a line fits the terminal. Keys are named by ID only.
Output d1-fair-limits.gif
Output d1-fair-limits.ascii

Set Shell "bash"
Set Width 960
Set Height 540
Set FontSize 11
Set Padding 16
Set Framerate 12
Set TypingSpeed 40ms
Set Theme "Builtin Dark"
Set PlaybackSpeed 1.5

# Hidden: the prompt, and a copy of demo-traffic's whole output in
# <scene>.log for media.sh's leak check (the .ascii capture holds only the
# screens at each command); what the terminal shows does not change.
Hide
Type `demo-traffic() { command demo-traffic "$@" 2>&1 | tee -a /vhs/d1-fair-limits.log; }`
Enter
Type "export PS1='$ ' && clear"
Enter
Show

Type "# D1 fair limits: the free plan allows 10/s (burst 20), the pro plan 100/s"
Enter
Type "demo-traffic probe --consumer free-co-mobile --route orders -n 26 --policy consumer-plan"
Enter
Wait@40s /^\$$/
Sleep 6s
Type "clear; demo-traffic probe --consumer pro-co-mobile --route orders -n 12 --policy consumer-plan"
Enter
Wait@40s /^\$$/
Sleep 6s
