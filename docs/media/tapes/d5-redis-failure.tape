# D5 Redis failure (RL-22 – RL-24; ADR-0099 §2): make demo-d5's scenario,
# demo-traffic run --scenario=d5 (45 s): at 10 s the redis-cut fault
# black-holes the demo gateways' Redis traffic at toxiproxy (through the
# control plane's audited fault switch); catalog keeps serving
# (fail_open), payments answers 503 (fail_closed), orders holds about 33/s
# per replica (degraded); then the cut ends and Redis decides again.
# deploy/demo/media.sh stops the base-load service first and starts it
# again after, as make demo-d5 does. Keys are named by ID only.
Output d5-redis-failure.gif
Output d5-redis-failure.ascii

Set Shell "bash"
Set Width 1200
Set Height 675
Set FontSize 11
Set Padding 16
Set Framerate 12
Set TypingSpeed 40ms
Set Theme "Builtin Dark"
Set PlaybackSpeed 3.0

# Hidden: the prompt, and a copy of demo-traffic's whole output in
# <scene>.log for media.sh's leak check (the .ascii capture holds only the
# screens at each command); what the terminal shows does not change.
Hide
Type `demo-traffic() { command demo-traffic "$@" 2>&1 | tee -a /vhs/d5-redis-failure.log; }`
Enter
Type "export PS1='$ ' && clear"
Enter
Show

Type "# D5 Redis failure: Redis cut at 10 s; fail-open, fail-closed and degraded routes"
Enter
Type "demo-traffic run --scenario=d5"
Enter
Wait@120s /^\$$/
Sleep 8s
