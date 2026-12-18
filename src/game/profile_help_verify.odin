package game

import "core:fmt"
import "core:strings"

verify_profile_help :: proc() {
	built:=profile_help_build()
	assert(len(built)>0 && !strings.contains(built,"\n"))
	plain:=profile_help_kind(false,"/path/default","","","",built)
	assert(plain==.Default)
	assert(profile_help_kind(false,"","","","",built)==.Disabled)
	assert(profile_help_kind(true,"","","","",built)==.Disabled)
	assert(profile_help_kind(true,"/tmp/my-save","","","",built)==.Unknown)
	s:=profile_help_kind(true,"/tmp/vault/profiles/qa-a/save","qa-a","snapshot",built,built)
	assert(s==.Snapshot)
	assert(profile_help_kind(true,"/tmp/vault/profiles/qa-a/save","qa-a","recovery",built,built)==.Recovery)
	assert(profile_help_kind(true,"/tmp/vault/profiles/qa-a/save","qa-a","named",built,built)==.Named)
	assert(profile_help_kind(false,"/tmp/vault/profiles/qa-a/save","qa-a","named",built,built)==.Unknown)
	assert(profile_help_kind(true,"/tmp/vault/profiles/qa-a/save","qa-a","named","different-build",built)==.Unknown)
	assert(profile_help_kind(true,"/tmp/vault/profiles/qa-a/save","wrong","named",built,built)==.Unknown)
	assert(profile_help_kind(true,"/tmp/vault/profiles/qa-a/save/","qa-a","named",built,built)==.Unknown)
	assert(profile_help_kind(true,"/tmp/vault/profiles/qa-a/save","../qa-a","named",built,built)==.Unknown)
	assert(!profile_help_slug("qa_a") && !profile_help_slug("-qa") && profile_help_slug("qa-a"))
	assert(profile_help_kind(true,"tmp/vault/profiles/qa-a/save","qa-a","named",built,built)==.Unknown)
	assert(profile_help_kind(true,"/tmp/../vault/profiles/qa-a/save","qa-a","named",built,built)==.Unknown)
	assert(profile_help_kind(true,"/tmp//vault/profiles/qa-a/save","qa-a","named",built,built)==.Unknown)
	assert(profile_help_kind(true,"/tmp/vault/profiles/qa-a/save","qa-a","undocumented",built,built)==.Unknown)
	assert(!profile_help_can_open(.Play) && !profile_help_can_open(.Rewinding) &&
	       !profile_help_can_open(.Review) && !profile_help_can_open(.Challenge_Menu))
	assert(profile_help_can_open(.Menu) && profile_help_can_open(.Pause))
	assert(profile_help_fd("/proc/self/fd/3") && profile_help_fd("/proc/self/fd/201"))
	assert(!profile_help_fd("/proc/self/fd/2") && !profile_help_fd("/proc/self/fd/003") &&
	       !profile_help_fd("/proc/self/fd/3/../4") && !profile_help_fd("/proc/self/fd/3x"))
	m:Profile_Help_Controls
	assert(!profile_help_step(&m,.Play,true,false,false,0,-1) && !m.open)
	assert(profile_help_step(&m,.Pause,true,true,false,0,-1) && m.open && !m.revealed)
	assert(profile_help_step(&m,.Pause,false,true,false,0,-1) && m.revealed)
	assert(profile_help_step(&m,.Pause,false,false,false,0,2) && m.rollback)
	assert(profile_help_step(&m,.Pause,false,false,true,0,-1) && !m.open && !m.revealed)
	assert(!profile_help_step(&m,.Pause,false,true,false,0,-1))
	pathbuf:[60]u8
	n:=profile_help_escape(pathbuf[:],"ABcd\n\tesc%\\\x1b")
	assert(string(pathbuf[:n])=="ABcd\\x0A\\x09esc%\\x5C\\x1B")
	fmt.println("PASS profile help #1–8: version, default/strict launcher claims/unknown, and non-mutating modal gates")
}
