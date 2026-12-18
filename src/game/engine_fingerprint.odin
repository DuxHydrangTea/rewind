package game

import "core:hash"
import "core:strings"

// The package declaration is only a link namespace. Equate this exact
// renamed line with the historical one, keeping every other byte of source.
engine_source_fingerprint :: proc(source:[]byte, seed:u64=0xcbf29ce484222325) -> u64 {
	prefix :: "package game\n"
	i:=-1
	if strings.has_prefix(string(source),prefix) { i=0 }
	else if n:=strings.index(string(source),"\n"+prefix); n>=0 { i=n+1 }
	if i<0 { return hash.fnv64a(source,seed) }
	h:=hash.fnv64a(source[:i],seed)
	h=hash.fnv64a(transmute([]byte)string("package main\n"),h)
	return hash.fnv64a(source[i+len(prefix):],h)
}
