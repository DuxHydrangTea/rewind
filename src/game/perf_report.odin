package game

import "core:fmt"
import "core:os"
import "core:strings"

perf_message_en,perf_message_vi:string
perf_file:[112]u8
perf_file_count:int

perf_preset_name :: proc(label:Perf_Preset) -> string {
	switch label {
	case .Off:return "normal"
	case .Full:return "full-preview"
	case .Low:return "low-preview"
	}
	return "normal"
}

perf_report_builder :: proc(out:^strings.Builder,sources:[]^Perf_Ring) {
	version:=strings.trim_space(string(#load("../../VERSION")))
	fmt.sbprintf(out,"report_version,game_version,preset,frame_ms,update_cpu_ms,draw_cpu_ms,present_and_cap_wall_ms,gpu_time_measured,window_width,window_height,cap_fps,particle_percent,parallax,hidden_window,frozen_scene,reduced_motion,no_flashes,simulation_hz,render_width,render_height\n")
	for r in sources {
		if r==nil { continue }
		for i in 0..<r.count {
			s:=perf_at(r,i)
			a,b,c:[32]byte
			up:=fmt.bprintf(a[:],"%.3f",s.update) if s.update_measured else ""
			draw:=fmt.bprintf(b[:],"%.3f",s.draw) if s.draw_measured else ""
			pres:=fmt.bprintf(c[:],"%.3f",s.present) if s.present_measured else ""
			fmt.sbprintf(out,"1,%s,%s,%.3f,%s,%s,%s,false,%d,%d,%d,%d,%t,%t,%t,%t,%t,%d,%d,%d\n",
				version,perf_preset_name(s.preset),s.frame,up,draw,pres,
				s.width,s.height,s.quality.cap,s.quality.particles,s.quality.parallax,s.hidden,
				s.preset!=.Off,s.reduced_motion,s.no_flashes,PERF_STEP_HZ,W,H)
		}
	}
}

perf_write_report :: proc(dir:string,src:[]^Perf_Ring,out:[]u8) -> (int,bool) {
	count:=0
	for r in src { if r!=nil { count+=r.count } }
	if dir=="" || count==0 { return 0,false }
	f,e:=os.create_temp_file(dir,"rewind-performance-*.csv")
	if e!=nil { return 0,false }
	name:=strings.clone(os.name(f))
	defer delete(name)
	payload:=strings.builder_make()
	defer strings.builder_destroy(&payload)
	perf_report_builder(&payload,src)
	data:=transmute([]byte)strings.to_string(payload)
	n,err:=os.write(f,data)
	closed:=os.close(f)
	if err!=nil || closed!=nil || n!=len(data) { os.remove(name); return 0,false }
	_,base:=os.split_path(name)
	k:=min(len(out),len(base))
	copy(out[:k],base[:k])
	return k,true
}

perf_export_request :: proc() {
	rings:=[3]^Perf_Ring{&perf_ring,&perf_preview.groups[0],&perf_preview.groups[1]}
	if rings[0].count+rings[1].count+rings[2].count==0 {
		perf_message_en,perf_message_vi="Enable the frame chart or run a preview first.","Bật biểu đồ hoặc xem thử trước khi xuất."
		perf_file_count=0
		return
	}
	n,ok:=perf_write_report(".",rings[:],perf_file[:])
	if !ok {
		perf_message_en,perf_message_vi="Could not write a local report here.","Không thể lưu báo cáo cục bộ ở đây."
		perf_file_count=0
		return
	}
	perf_file_count=n
	perf_message_en,perf_message_vi="Saved locally: ","Đã lưu cục bộ: "
}

perf_report_status :: proc() -> (string,string) {
	return perf_message_en,perf_message_vi
}
