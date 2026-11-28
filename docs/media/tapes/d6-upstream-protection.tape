# D6 Upstream protection (GW-13, GW-14; ADR-0099 §2): make demo-d6's
# scenario, demo-traffic run --scenario=d6 (70 s): at 10 s the
# upstream-slow fault delays every orders endpoint 4 s at toxiproxy; the
# circuits open on all three replicas, retries stop at the budget
# (budget_exhausted grows), and after the fault the circuits close.
# deploy/demo/media.sh stops the base-load service first and starts it
# again after, as make demo-d6 does. Keys are named by ID only.
Output d6-upstream-protection.gif
Output d6-upstream-protection.ascii

Set Shell "bash"
Set Width 1400
Set Height 560
Set FontSize 11
Set Padding 16
Set Framerate 12
Set TypingSpeed 40ms
Set Theme "Builtin Dark"
Set PlaybackSpeed 4.5

# Hidden: the prompt, and a copy of demo-traffic's whole output in
# <scene>.log for media.sh's leak check (the .ascii capture holds only the
# screens at each command); what the terminal shows does not change.
Hide
Type `demo-traffic() { command demo-traffic "$@" 2>&1 | tee -a /vhs/d6-upstream-protection.log; }`
Enter
Type "export PS1='$ ' && clear"
Enter
Show

Type "# D6 upstream protection: orders slowed 4 s at 10 s; breakers and the retry budget"
Enter
Type "demo-traffic run --scenario=d6"
Enter
Wait@150s /^\$$/
Sleep 10s
