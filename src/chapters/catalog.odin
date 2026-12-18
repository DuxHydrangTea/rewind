package chapters

// Static public copy only. Authored geometry and simulated goals live in the
// application, not in localized text or in an asset loader.
Campaign_Titles :: [5]string{"FIRST LIGHT","THE BREACH","NIGHT FERRY","TWO DEBTS","LAST RETURN"}
Campaign_Goals :: [5]string{"NEXT / BRIDGE SWITCH","NEXT / FERRY AND PLATE","NEXT / TWO ROUTES","NEXT / TIMED BEAM","FINAL / KEEP YOUR ECHOES"}
Wind_Titles :: [7]string{
	"WIND SIGNS", "THE UPDRAFT", "LAST SAFE STEP", "A STEP FROM THE PAST",
	"BELT LINE", "CARRY THE ECHO", "CONCOURSE TRIAL",
}
Water_Titles :: [7]string{
	"SHALLOW SHORE", "CROSS CURRENTS", "AIR CHAMBER", "FLOATING STEP",
	"FLOOD VALVE", "BELOW THE SURFACE", "TIDAL LOCK",
}
Rhythm_Titles :: [7]string{
	"WAIT FOR GREEN","OFFSET STEPS","THE ECHO BRAKE","HALF A BEAT",
	"TWO WAYS THROUGH","THE SECOND PASS","CLOCKWORK RELAY",
}
Cable_Titles :: [7]string{
	"FIRST BOARD","THE RELEASE","SWITCHYARD","HOLD THE LEVER",
	"BRIDGE OR CABLE","SECOND LANDING","LAST CONNECTION",
}
Subchapter_Title :: proc(titles:[7]string, id:int) -> string { return titles[clamp(id,1,len(titles))-1] }
Campaign_Goal :: proc(stage:int) -> string {
	goals:=Campaign_Goals
	return goals[stage]
}
