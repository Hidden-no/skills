---- MODULE Lease ----
EXTENDS Naturals

CONSTANTS People, GuardVersion

VARIABLES doc, read, phase

vars == <<doc, read, phase>>

Init ==
  /\ doc = [ver |-> 0, names |-> {}]
  /\ read = [p \in People |-> doc]
  /\ phase = [p \in People |-> "idle"]

Read(p) ==
  /\ phase[p] \in {"idle", "refused"}
  /\ read' = [read EXCEPT ![p] = doc]
  /\ phase' = [phase EXCEPT ![p] = "read"]
  /\ UNCHANGED doc

Write(p) ==
  /\ phase[p] = "read"
  /\ IF GuardVersion /\ doc.ver # read[p].ver
     THEN /\ phase' = [phase EXCEPT ![p] = "refused"]
          /\ UNCHANGED doc
     ELSE /\ phase' = [phase EXCEPT ![p] = "saved"]
          /\ doc' = [ver |-> doc.ver + 1, names |-> read[p].names \cup {p}]
  /\ UNCHANGED read

Next == \E p \in People : Read(p) \/ Write(p)

Spec == Init /\ [][Next]_vars

SavedKept == \A p \in People : phase[p] = "saved" => p \in doc.names

====
