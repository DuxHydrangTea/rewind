package profile

import "core:strings"

VERSION_ROWS :: 64
VERSION_WIRE_MAX :: 4096
VERSION_HEADER :: "REWIND_VERSIONS\t1\n"
Version_Status :: enum {Verified,Consistent,Missing_Binary,Missing_Archive,Mismatch,Invalid,Unsupported,Unknown}
Version_Source :: enum {Dist,Package}
Version_Row :: struct {round:int,status:Version_Status,source:Version_Source}
Version_Catalogue :: struct {rows:[VERSION_ROWS]Version_Row,count:int}

version_status :: proc(word:string) -> (Version_Status,bool) {
	switch word {
	case "verified": return .Verified,true
	case "consistent": return .Consistent,true
	case "missing-binary": return .Missing_Binary,true
	case "missing-archive": return .Missing_Archive,true
	case "mismatch": return .Mismatch,true
	case "invalid": return .Invalid,true
	case "unsupported": return .Unsupported,true
	case "unknown": return .Unknown,true
	}
	return .Unknown,false
}

version_round :: proc(word:string) -> (int,bool) {
	if len(word)<1 || len(word)>4 || word[0]=='0' { return 0,false }
	value:=0
	for b in transmute([]u8)word {
		if b<'0' || b>'9' { return 0,false }
		value=value*10+int(b-'0')
	}
	return value,true
}

version_catalogue_decode :: proc(input:string,dst:^Version_Catalogue) -> bool {
	dst^={}
	if len(input)>VERSION_WIRE_MAX || !strings.has_prefix(input,VERSION_HEADER) { return false }
	candidate:Version_Catalogue
	rest:=input[len(VERSION_HEADER):]
	for len(rest)>0 {
		end:=strings.index_byte(rest,'\n')
		if end<0 || candidate.count>=len(candidate.rows) { return false }
		line:=rest[:end]
		rest=rest[end+1:]
		x:=strings.index_byte(line,'\t')
		if x<1 { return false }
		n,ok:=version_round(line[:x])
		if !ok { return false }
		line=line[x+1:]
		y:=strings.index_byte(line,'\t')
		if y<1 { return false }
		s,known:=version_status(line[:y])
		if !known { return false }
		source:Version_Source
		switch line[y+1:] {
		case "dist": source=.Dist
		case "package": source=.Package
		case: return false
		}
		i:=candidate.count
		for j in 0..<candidate.count {
			prior:=candidate.rows[j]
			if prior.round==n { return false }
			if i==candidate.count && n>prior.round { i=j }
		}
		for j:=candidate.count; j>i; j-=1 { candidate.rows[j]=candidate.rows[j-1] }
		candidate.rows[i]={n,s,source}
		candidate.count+=1
	}
	dst^=candidate
	return true
}
