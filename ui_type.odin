package main

import "core:unicode"
import "core:unicode/utf8"
import rl "vendor:raylib"

// Meridian: an original narrow geometric UI face. Coordinates are grouped
// in x/y pairs; a space lifts the pen. Caps have an eight-unit body, and
// the independent lower case has an actual x-height and descenders. Every
// outline is compiled with the program; no font files, fallback, or I/O.
UI_Face_Path :: struct { strokes:string, advance:f32 }
UI_Face_Letter :: struct { base,shape,tone:u8 }

ui_face_path :: proc(g:u8) -> UI_Face_Path {
	switch g {
	case ' ': return {"",3.25}
	case 'A': return {"08203058 1545",7.15}
	case 'B': return {"08004051524303 03435355464808",7.25}
	case 'C': return {"5140100107174757",7.0}
	case 'D': return {"0800304252574708",7.25}
	case 'E': return {"50000858 0444",6.85}
	case 'F': return {"500008 0444",6.75}
	case 'G': return {"51401001071747575333",7.5}
	case 'H': return {"0008 5058 0454",7.25}
	case 'I': return {"0030 1810 0838",4.65}
	case 'J': return {"5057461707",6.85}
	case 'K': return {"0008 5005 2458",7.1}
	case 'L': return {"000858",6.72}
	case 'M': return {"0800346068",8.4}
	case 'N': return {"08005850",7.3}
	case 'O': return {"104051575818070110",7.45}
	case 'P': return {"08004051534303",7.15}
	case 'Q': return {"104051575818070110 366a",7.8}
	case 'R': return {"08004051534303 3358",7.15}
	case 'S': return {"514010010213445557481807",7.07}
	case 'T': return {"0060 3038",7.45}
	case 'U': return {"000717475750",7.3}
	case 'V': return {"00283860",7.65}
	case 'W': return {"0018355870",8.9}
	case 'X': return {"0058 5008",7.1}
	case 'Y': return {"003450 3438",7.0}
	case 'Z': return {"00500858",7.2}
	case 'a': return {"43431304071848575443 5358",6.25}
	case 'b': return {"0008 0413435457481807",6.25}
	case 'c': return {"5343130407184857",6.12}
	case 'd': return {"5058 5343130407184857",6.25}
	case 'e': return {"05554543130407184857",6.25}
	case 'f': return {"50302128 0454",5.8}
	case 'g': return {"5343130407174757535a491909",6.25}
	case 'h': return {"0008 0413435458",6.25}
	case 'i': return {"1212 1418",3.15}
	case 'j': return {"2222 24292a1b0b",3.7}
	case 'k': return {"0008 5306 2558",6.05}
	case 'l': return {"10172838",3.65}
	case 'm': return {"080413233438 3443536468",7.85}
	case 'n': return {"080413435458",6.25}
	case 'o': return {"134354574818070413",6.25}
	case 'p': return {"030b 0413435457481807",6.25}
	case 'q': return {"535b 5343130407184857",6.25}
	case 'r': return {"0804134354",5.7}
	case 's': return {"53431304154556481807",6.02}
	case 't': return {"20273848 0454",5.35}
	case 'u': return {"03071848575358",6.25}
	case 'v': return {"03283853",6.22}
	case 'w': return {"0318355873",8.55}
	case 'x': return {"0358 5308",6.22}
	case 'y': return {"0337 53382a1b0b",6.18}
	case 'z': return {"03530858",6.22}
	case '0': return {"104051575818070110 1652",7.15}
	case '1': return {"023038 1858",6.2}
	case '2': return {"011040515242070858",7.05}
	case '3': return {"004051534324435557481807",7.05}
	case '4': return {"400555 4048",7.1}
	case '5': return {"50000434455657481807",7.1}
	case '6': return {"51401001071747575645351504",7.1}
	case '7': return {"005028",6.95}
	case '8': return {"104051523313020110 133354574818070613",7.15}
	case '9': return {"515740100103143454 57481807",7.15}
	case '.': return {"1717",3.0}
	case ',': return {"171709",3.0}
	case ':': return {"1313 1717",3.0}
	case ';': return {"1313 171709",3.0}
	case '-': return {"0444",5.4}
	case '_': return {"0858",6.5}
	case '/': return {"0850",6.1}
	case '\\': return {"0058",6.1}
	case '+': return {"0454 2227",6.5}
	case '=': return {"0353 0656",6.5}
	case '*': return {"2026 0432 0245",5.65}
	case '|': return {"1019",3.15}
	case '!': return {"1015 1717",3.2}
	case '?': return {"0110405153432526 2828",6.3}
	case '\'': return {"1012",2.8}
	case '"': return {"1012 3032",4.65}
	case '(': return {"301103060829",4.25}
	case ')': return {"001123260809",4.25}
	case '[': return {"30000838",4.25}
	case ']': return {"00303808",4.25}
	case '<': return {"410445",6.15}
	case '>': return {"014405",6.15}
	case '%': return {"0860 0010110100 4757584847",7.65}
	case '#': return {"2018 5048 0353 0656",7.1}
	case '&': return {"58350201104041423207184857",7.45}
	case '@': return {"585818070110505357 533314174754",7.7}
	case '^': return {"033053",6.3}
	case '~': return {"0413244354",6.3}
	case '$': return {"514010010213445557481807 3038",7.1}
	case '`': return {"0012",3.0}
	case '{': return {"3010130415161929",4.85}
	case '}': return {"0020233425262909",4.85}
	case 128: return {"0464 416447",7.65} // right arrow
	case 129: return {"0464 416447",7.65} // left arrow, decoded separately
	case 130: return {"0808 3838 6868",7.65} // ellipsis
	case 131: return {"0464",7.6} // en/em dash
	case 132: return {"043768",7.6} // check
	case 133: return {"1414 5454",6.6} // middle dots
		}
	return {"0110405153432526 2828",6.3}
}

ui_face_next :: proc(s:string,cursor:^int) -> UI_Face_Letter {
	r,n:=utf8.decode_rune(s[cursor^:])
	cursor^+=max(1,n)
	v:=UI_Face_Letter{'?',0,0}
	if r>=32 && r<127 { v.base=u8(r) }
	else {
		switch r {
		case '→': v.base=128
		case '←': v.base=129
		case '…': v.base=130
		case '–','—','−': v.base=131
		case '✓': v.base=132
		case '·','•': v.base=133
		case '’','‘': v.base='\''
		case '“','”': v.base='"'
		case '\u00a0','\t','\n': v.base=' '
		case:
			b,shape,tone:=ui_vi_parts(r)
			if b!=' ' {
				if b>='A' && b<='Z' && unicode.is_lower(r) { b+='a'-'A' }
				v={b,shape,tone}
			}
		}
	}
	// Accept canonical decomposition, including dot-below followed by an
	// upper shape. A malformed/foreign codepoint remains visible as '?'.
	if (v.base>='A' && v.base<='Z') || (v.base>='a' && v.base<='z') {
		for cursor^<len(s) && s[cursor^]>=128 {
			m,k:=utf8.decode_rune(s[cursor^:])
			switch m {
			case '\u0306': v.shape=1
			case '\u0302': v.shape=2
			case '\u031b': v.shape=3
			case '\u0335': v.shape=4
			case '\u0300': v.tone=1
			case '\u0301': v.tone=2
			case '\u0309': v.tone=3
			case '\u0303': v.tone=4
			case '\u0323': v.tone=5
			case: return v
			}
			cursor^+=k
		}
	}
	return v
}

ui_face_measure :: proc(text:string,s:f32) -> f32 {
	x:f32
	i:=0
	for i<len(text) {
		g:=ui_face_next(text,&i)
		x+=ui_face_path(g.base).advance
	}
	return x*s
}

ui_face_coord :: proc(n:u8) -> f32 { return f32(n-'0') if n<='9' else 10+f32(n-'a') }

ui_face_marks :: proc(g:UI_Face_Letter,p:Vec,s,width,thick:f32,c:rl.Color) {
	if g.shape==0 && g.tone==0 { return }
	lower:=g.base>='a' && g.base<='z'
	top:=f32(3) if lower else 0
	x:=p.x+s*min(3,max(1,(width-1.2)*0.48))
	y:=p.y+(top-1.05)*s
	a:=thick*0.86
	switch g.shape {
	case 1:
		line(x-1.55*s,y-1.5*s,x-0.70*s,y-0.35*s,a,c)
		line(x-0.70*s,y-0.35*s,x+0.70*s,y-0.35*s,a,c)
		line(x+0.70*s,y-0.35*s,x+1.55*s,y-1.5*s,a,c)
	case 2:
		line(x-1.55*s,y-0.2*s,x,y-1.8*s,a,c)
		line(x,y-1.8*s,x+1.55*s,y-0.2*s,a,c)
	case 3:
		h:=p.x+s*(width-1.20)
		line(h-0.45*s,p.y+(top+0.60)*s,h+0.50*s,p.y+(top+0.20)*s,a,c)
		line(h+0.50*s,p.y+(top+0.20)*s,h+0.65*s,p.y+(top-1.45)*s,a,c)
	case 4:
		if lower { line(p.x+3.55*s,p.y+1.15*s,p.x+6.20*s,p.y+1.15*s,a,c) }
		else { line(p.x-0.55*s,p.y+4*s,p.x+2.5*s,p.y+4*s,a,c) }
	case: // no shape
	}
	if g.shape==1 || g.shape==2 { y-=2.4*s; x+=0.55*s }
	else { y-=0.22*s }
	switch g.tone {
	case 1: line(x-1.30*s,y-1.45*s,x+0.35*s,y,a,c)
	case 2: line(x-0.55*s,y,x+1.05*s,y-1.45*s,a,c)
	case 3:
		line(x-0.60*s,y-1.55*s,x+0.60*s,y-1.55*s,a,c)
		line(x+0.60*s,y-1.55*s,x+0.70*s,y-0.85*s,a,c)
		line(x+0.70*s,y-0.85*s,x+0.10*s,y-0.25*s,a,c)
	case 4:
		line(x-1.60*s,y-0.4*s,x-0.75*s,y-1.5*s,a,c)
		line(x-0.75*s,y-1.5*s,x+0.40*s,y-0.60*s,a,c)
		line(x+0.40*s,y-0.60*s,x+1.35*s,y-1.4*s,a,c)
	case 5:
		r:=f32(9.85) if g.base!='y' else 11.85
		rl.DrawCircleV({x,p.y+r*s},max(0.84,thick*0.66),c)
	case: // no tone
	}
}

ui_face_letter :: proc(g:UI_Face_Letter,at:Vec,s:f32,c:rl.Color) -> f32 {
	glyph:=ui_face_path(g.base)
	a:=max(1.18,s*1.12)
	strokes:=glyph.strokes
	if g.base=='i' && g.tone!=0 && g.tone!=5 { strokes="1418" }
	prev:Vec
	pen:=false
	i:=0
	for i<len(strokes) {
		if strokes[i]==' ' { pen=false; i+=1; continue }
		x:=ui_face_coord(strokes[i]); y:=ui_face_coord(strokes[i+1]); i+=2
		if g.base==129 { x=6-x }
		p:=at+Vec{x*s,y*s}
		if pen {
			if p==prev { rl.DrawCircleV(p,a*0.70,c) }
			else { rl.DrawLineEx(prev,p,a,c) }
		}
		prev,pen=p,true
	}
	ui_face_marks(g,at,s,glyph.advance,a,c)
	return s*glyph.advance
}

ui_face_draw :: proc(text:string,x,y,s:f32,c:rl.Color,max_width:f32=0) {
	if text=="" || s<=0 { return }
	size:=s
	cut:=false
	if max_width>0 {
		measure:=ui_face_measure(text,s)
		if measure>max_width {
			size=max(s*0.64,s*max_width/measure)
			cut=measure*size/s>max_width+0.1
		}
	}
	limit:=x+max_width-8*size
	at:=x
	i:=0
	for i<len(text) {
		g:=ui_face_next(text,&i)
		if cut && at+size*ui_face_path(g.base).advance>limit {
			if at+8*size<=x+max_width { _=ui_face_letter({130,0,0},{at,y},size,c) }
			return
		}
		at+=ui_face_letter(g,{at,y},size,c)
	}
}

ui_face_center :: proc(en,vi:string,x,y,s:f32,c:rl.Color) {
	msg:=ui_words(en,vi)
	u:=s*0.9
	ui_face_draw(msg,x-ui_face_measure(msg,u)/2,y,u,c)
}
