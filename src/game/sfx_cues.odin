package game

import "core:math"
import rl "vendor:raylib"

UI_Cue :: enum {Rewind, Ready, Stone, Echo, Ferry, Click}
ui_sound: [UI_Cue]rl.Sound
ui_audio_ready: bool
UI_HZ :: 24000

ui_cue_len :: proc(cue:UI_Cue) -> f32 {
	switch cue {
	case .Rewind: return 0.26
	case .Ready: return 0.13
	case .Stone: return 0.10
	case .Echo: return 0.14
	case .Ferry: return 0.12
	case .Click: return 0.08
	}
	return 0
}

ui_pcm_cue :: proc(out:[]i16, cue:UI_Cue) {
	for i in 0..<len(out) {
		t:=f32(i)/UI_HZ
		k:=f32(i)/f32(max(1,len(out)-1))
		env:=min(1,t*800)*(1-k)*(1-k)
		v:f32
		switch cue {
		case .Rewind: v=math.sin(2*math.PI*t*(760-880*t))
		case .Ready: v=math.sin(2*math.PI*t*660)*0.78+math.sin(2*math.PI*t*880)*0.22
		case .Stone: v=math.sin(2*math.PI*t*(160-620*t))*0.75+f32((i*i*17)%111-55)/230
		case .Echo: v=math.sin(2*math.PI*t*(430+380*t))
		case .Ferry: v=math.sin(2*math.PI*t*270)*0.50+math.sin(2*math.PI*t*395)*0.50
		case .Click: v=math.sin(2*math.PI*t*(430+960*t))*0.45
		}
		out[i]=i16(clamp(v*env*7600,-7600,7600))
	}
}

ui_sound_open :: proc() {
	if ui_audio_ready { return }
	rl.InitAudioDevice()
	if !rl.IsAudioDeviceReady() { return }
	ui_audio_ready=true
	buf:[int(UI_HZ*0.26)]i16
	for cue in UI_Cue {
		n:=min(len(buf),int(UI_HZ*ui_cue_len(cue)))
		ui_pcm_cue(buf[:n],cue)
		w:=rl.Wave{frameCount=u32(n),sampleRate=UI_HZ,sampleSize=16,channels=1,data=&buf[0]}
		s:=rl.LoadSoundFromWave(w)
		if rl.IsSoundValid(s) {
			ui_sound[cue]=s
			rl.SetSoundVolume(s,ui_cue_gain(cue,ui_settings()^))
		}
	}
}

ui_sound_close :: proc() {
	if !ui_audio_ready { return }
	for s in ui_sound { if rl.IsSoundValid(s) { rl.UnloadSound(s) } }
	ui_sound={}
	rl.CloseAudioDevice()
	ui_audio_ready=false
}

ui_play_cue :: proc(cue:UI_Cue) {
	if ui_audio_ready && rl.IsSoundValid(ui_sound[cue]) {
		gain:=ui_cue_gain(cue,ui_settings()^)
		rl.SetSoundVolume(ui_sound[cue],gain)
		if gain>0 { rl.PlaySound(ui_sound[cue]) }
	}
}

ui_sound_start_rewind :: proc() { ui_sound_stop(); ui_play_cue(.Rewind) }
ui_sound_ready :: proc() { ui_sound_stop(); ui_play_cue(.Ready) }

ui_sound_stop :: proc() {
	if !ui_audio_ready { return }
	cues:=[?]UI_Cue{.Rewind,.Ready}
	for cue in cues { if rl.IsSoundValid(ui_sound[cue]) { rl.StopSound(ui_sound[cue]) } }
}

ui_sound_touch :: proc(kind:UI_Feet) {
	switch kind {
	case .Stone: ui_play_cue(.Stone)
	case .Echo: ui_play_cue(.Echo)
	case .Ferry: ui_play_cue(.Ferry)
	}
}

ui_cue_gain :: proc(cue:UI_Cue,s:UI_Bindings) -> f32 {
	channel:=s.menu_volume if cue==.Click else s.game_volume
	return 0.32*f32(min(s.master_volume,100))*f32(min(channel,100))/10000
}

ui_sound_click :: proc() { ui_play_cue(.Click) }

ui_sound_apply_mix :: proc() {
	if !ui_audio_ready { return }
	for cue in UI_Cue {
		if rl.IsSoundValid(ui_sound[cue]) {
			rl.SetSoundVolume(ui_sound[cue],ui_cue_gain(cue,ui_settings()^))
		}
	}
}
