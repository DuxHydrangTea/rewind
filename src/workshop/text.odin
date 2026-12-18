package workshop

import "core:unicode/utf8"

NAME_CAP :: 32
Name :: struct {bytes:[NAME_CAP]byte, len:int}
Name_Text :: proc(n:^Name) -> string { return transmute(string)n.bytes[:n.len] }
Valid_Name_Byte :: proc(c:u8) -> bool {
	return ('a'<=c && c<='z') || ('A'<=c && c<='Z') || ('0'<=c && c<='9') || c=='-' || c=='_' || c==' '
}
Valid_Name :: proc(s:string) -> bool {
	if len(s)==0 || len(s)>NAME_CAP || s[0]==' ' || s[len(s)-1]==' ' { return false }
	letter:=false
	for c in transmute([]byte)s {
		if !Valid_Name_Byte(c) { return false }
		letter=letter || c!='-' && c!='_' && c!=' '
	}
	return letter
}
Set_Name :: proc(n:^Name,s:string) {
	n.len=min(len(s),NAME_CAP)
	copy(n.bytes[:n.len],transmute([]byte)s[:n.len])
}
NOTE_CAP :: 512
NOTE_LINES :: 8

Notes :: struct {bytes:[NOTE_CAP]u8,len:int}
Notes_Text :: proc(n:^Notes) -> string {
	return transmute(string)n.bytes[:n.len]
}
Valid_Note_Char :: proc(r:rune) -> bool {
	return utf8.valid_rune(r) &&
	       (r=='\n' || r>=32 && !(r>=127 && r<=159) &&
	        !(r>=0x202a && r<=0x202e) && !(r>=0x2066 && r<=0x2069))
}
Add_Note_Rune :: proc(n:^Notes,r:rune) -> bool {
	if !Valid_Note_Char(r) { return false }
	if r=='\n' {
		newlines:=0
		for c in n.bytes[:n.len] { if c=='\n' { newlines+=1 } }
		if newlines+1>=NOTE_LINES { return false }
	}
	buf,count:=utf8.encode_rune(r)
	if count>NOTE_CAP-n.len { return false }
	copy(n.bytes[n.len:n.len+count],buf[:count])
	n.len+=count
	return true
}
Backspace_Note :: proc(n:^Notes) {
	if n.len<=0 { return }
	_,size:=utf8.decode_last_rune(n.bytes[:n.len])
	old:=n.len
	n.len-=size
	for i in n.len..<old { n.bytes[i]=0 }
}
Set_Notes :: proc(n:^Notes,s:string) -> bool {
	if len(s)>NOTE_CAP || !utf8.valid_string(s) { return false }
	result:Notes
	for c in s {
		if !Add_Note_Rune(&result,c) { return false }
	}
	n^=result
	return true
}
Notes_Prefix :: proc(n:^Notes,limit:int) -> string {
	s:=Notes_Text(n)
	count:=0
	for cp,at in s {
		if cp=='\n' || count>=limit { return s[:at] }
		count+=1
	}
	return s
}
