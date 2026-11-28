# D3 Distributed accuracy (RL-11 – RL-14; ADR-0099 §2): make demo-d3's
# scenario, demo-traffic run --scenario=d3 (60 s): pro-co-mobile sends
# 200/s to payments (limit 100/s) round robin over gateway-1 … gateway-3
# on top of the base load; the admitted rate holds the 100/s line, split
# across the three replicas, then the summary. deploy/demo/media.sh stops
# the base-load service first and starts it again after, as make demo-d3
# does. Keys are named by ID only.
Output d3-distributed-accuracy.gif
Output d3-distributed-accuracy.ascii

Set Shell "bash"
Set Width 1200
Set Height 675
Set FontSize 11
Set Padding 16
Set Framerate 12
Set TypingSpeed 40ms
Set Theme "Builtin Dark"
Set PlaybackSpeed 4.0

# Hidden: the prompt, and a copy of demo-traffic's whole output in
# <scene>.log for media.sh's leak check (the .ascii capture holds only the
# screens at each command); what the terminal shows does not change.
Hide
Type `demo-traffic() { command demo-traffic "$@" 2>&1 | tee -a /vhs/d3-distributed-accuracy.log; }`
Enter
Type "export PS1='$ ' && clear"
Enter
Show

Type "# D3 distributed accuracy: 200/s against a 100/s limit over three replicas"
Enter
Type "demo-traffic run --scenario=d3"
Enter
Wait@150s /^\$$/
Sleep 10s
