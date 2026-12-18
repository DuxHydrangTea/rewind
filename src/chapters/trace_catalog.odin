package chapters

Trace_Titles :: [7]string{
	"Twin Footprints","Record the Leap","Open Window","Two Frequencies",
	"The Standing Echo","The Long Way","Rewrite the Trace",
}
Trace_Titles_VI :: [7]string{
	"Hai dấu chân","Ghi lại cú nhảy","Khe cửa mở","Hai tần số",
	"Bóng làm bậc","Đường vòng","Ghi lại dấu vọng",
}

Trace_Title :: proc(id:int,vi:=false)->string {
	names:=Trace_Titles_VI if vi else Trace_Titles
	return names[clamp(id,1,len(names))-1]
}
