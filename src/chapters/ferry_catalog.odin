package chapters

Ferry_Titles :: [4]string{"Call the Ferry","Change Levels","The Dock Remembers","Two Landings"}
Ferry_Titles_VI :: [4]string{"Gọi Bến","Đổi Tầng","Bến Còn Nhớ","Hai Cách Cập"}

Ferry_Title :: proc(index:int,vi:=false) -> string {
	if index<1 || index>len(Ferry_Titles) { return "" }
	names:=Ferry_Titles_VI if vi else Ferry_Titles
	return names[index-1]
}
