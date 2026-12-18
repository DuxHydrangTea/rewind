package ui

import "core:strings"
import rl "vendor:raylib"

Story_Identity :: enum {Linh,Radio,Kha}

// No Game or palette dependency. A round hood and scarf, mechanical mesh,
// and square work cap remain distinct even if all render in the same ink.
Draw_Story_Identity :: proc(kind:Story_Identity,p:rl.Vector2,s:f32,paper,ink:rl.Color) {
	x,y:=p.x,p.y
	a:=max(f32(1.5),s*0.075)
	switch kind {
	case .Linh:
		rl.DrawRing(p,s*0.68,s*0.78,5,357,35,paper)
		rl.DrawRectangleRounded({x-s*0.34,y-s*0.41,s*0.70,s*0.65},0.70,7,paper)
		block(x+s*0.04,y-s*0.25,s*0.28,s*0.11,ink)
		line(x-s*0.40,y+s*0.32,x+s*0.41,y+s*0.32,a*2,paper)
		line(x-s*0.30,y+s*0.34,x-s*0.59,y+s*0.59,a*2,paper)
		line(x-s*0.59,y+s*0.59,x-s*0.89,y+s*0.46,a*2,paper)
	case .Radio:
		r:=rl.Rectangle{x-s*0.70,y-s*0.54,s*1.40,s*1.16}
		rl.DrawRectangleRoundedLinesEx(r,0.18,4,a,paper)
		for i in 0..<3 {
			line(x-s*0.41,y+(f32(i)-1)*s*0.24,x+s*0.18,y+(f32(i)-1)*s*0.24,a,paper)
		}
		rl.DrawCircleV({x+s*0.43,y+s*0.20},s*0.10,paper)
		line(x-s*0.37,y-s*0.55,x-s*0.67,y-s*0.89,a,paper)
		line(x-s*0.10,y-s*0.66,x+s*0.19,y-s*0.89,a,paper)
		line(x+s*0.15,y-s*0.55,x+s*0.52,y-s*0.73,a,paper)
	case .Kha:
		line(x-s*0.68,y+s*0.68,x-s*0.68,y-s*0.61,a,paper)
		line(x+s*0.68,y+s*0.68,x+s*0.68,y-s*0.61,a,paper)
		line(x-s*0.68,y+s*0.68,x+s*0.68,y+s*0.68,a,paper)
		line(x-s*0.68,y-s*0.61,x+s*0.68,y-s*0.61,a,paper)
		block(x-s*0.36,y-s*0.43,s*0.67,s*0.24,paper)
		line(x-s*0.37,y-s*0.18,x+s*0.46,y-s*0.18,a,paper)
		rl.DrawRectangleRounded({x-s*0.30,y-s*0.11,s*0.60,s*0.38},0.23,4,paper)
		block(x+s*0.08,y-s*0.05,s*0.16,s*0.05,ink)
		line(x-s*0.43,y+s*0.47,x+s*0.42,y+s*0.47,a*2,paper)
		block(x+s*0.16,y+s*0.39,s*0.16,s*0.19,ink)
	}
}

Story_Paragraph :: struct {lines:[4]string,n:int,overflow:bool}

// Greedy by measured glyph clusters; keeps an accented letter whole even at
// an unusually long unspaced word. Returned lines only borrow authored text.
Wrap_Story :: proc(text:string,scale,width:f32) -> Story_Paragraph {
	out:Story_Paragraph
	rest:=strings.trim_space(text)
	if scale<=0 || width<=0 { out.overflow=rest!=""; return out }
	for len(rest)>0 && out.n<len(out.lines) {
		at,cut,word:=0,0,0
		used:f32
		for at<len(rest) {
			before:=at
			g:=Decode(rest,&at)
			if g.base==' ' && before>0 { word=before }
			advance:=Glyph(g.base).advance*scale
			if used+advance>width && before>0 { break }
			used+=advance
			cut=at
		}
		if cut<len(rest) && word>0 { cut=word }
		if cut<=0 { break }
		out.lines[out.n]=strings.trim_space(rest[:cut])
		out.n+=1
		rest=strings.trim_space(rest[cut:])
	}
	out.overflow=rest!=""
	return out
}
