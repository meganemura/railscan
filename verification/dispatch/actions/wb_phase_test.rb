require_relative "wb_phase"
edges=[[:entry,:a,1,true],[:a,:b,2,false],[:b,:a,3,false],[:b,:read,4,false]]
states=DeadlinePhase.compute(edges,[:entry])
raise unless states.include?([:read,:after]) && !states.include?([:read,:before])
raise unless DeadlinePhase.compute(edges,[:entry,:a]).include?([:read,:before])
raise unless DeadlinePhase.compute(edges+[[:entry,:read,5,false]],[:entry]).include?([:read,:before])
raise unless DeadlinePhase.compute(edges,[:other])==[[:other,:before]]
