package game

import "core:bytes"
import "core:fmt"
import c "core:c"
import rl "vendor:raylib"

when ODIN_OS==.Linux {
	// Read the real Raylib/GLFW handlers off this hidden test window alone.
	// No OS-level input synthesis or UI access outside the fixture.
	foreign import editor_r15_libc "system:c"
	Editor_R15_Key :: #type proc "c"(rawptr,c.int,c.int,c.int,c.int)
	Editor_R15_Cursor :: #type proc "c"(rawptr,f64,f64)
	Editor_R15_Mouse :: #type proc "c"(rawptr,c.int,c.int,c.int)
	foreign editor_r15_libc {
		glfwGetCurrentContext :: proc "c"() -> rawptr ---
		glfwSetKeyCallback :: proc "c"(rawptr,Editor_R15_Key) -> Editor_R15_Key ---
		glfwSetCursorPosCallback :: proc "c"(rawptr,Editor_R15_Cursor) -> Editor_R15_Cursor ---
		glfwSetMouseButtonCallback :: proc "c"(rawptr,Editor_R15_Mouse) -> Editor_R15_Mouse ---
	}
	Editor_R15_Input :: struct {win:rawptr,key:Editor_R15_Key,cursor:Editor_R15_Cursor,mouse:Editor_R15_Mouse}

	editor_r15_keys :: proc() -> (i:Editor_R15_Input) {
		i.win=glfwGetCurrentContext()
		assert(i.win!=nil && rl.IsWindowState({.WINDOW_HIDDEN}))
		i.key=glfwSetKeyCallback(i.win,nil)
		_=glfwSetKeyCallback(i.win,i.key)
		i.cursor=glfwSetCursorPosCallback(i.win,nil)
		_=glfwSetCursorPosCallback(i.win,i.cursor)
		i.mouse=glfwSetMouseButtonCallback(i.win,nil)
		_=glfwSetMouseButtonCallback(i.win,i.mouse)
		assert(i.key!=nil && i.cursor!=nil && i.mouse!=nil)
		return
	}
	editor_r15_key :: proc(g:^Game,i:Editor_R15_Input,k:rl.KeyboardKey) {
		i.key(i.win,c.int(k),0,1,0)
		assert(rl.IsKeyPressed(k) && editor_menu(g))
		i.key(i.win,c.int(k),0,0,0)
		paint(g,false)
	}
	editor_r15_cursor :: proc(i:Editor_R15_Input,cell:int) {
		b:=editor_grid_box(cell)
		clip:=ui_window_rect()
		i.cursor(i.win,f64(clip.x+(b.x+b.width/2)*clip.width/W),f64(clip.y+(b.y+b.height/2)*clip.height/H))
	}
	editor_r15_press :: proc(g:^Game,i:Editor_R15_Input,press:bool) {
		i.mouse(i.win,0,c.int(press),0)
		assert(editor_menu(g))
		paint(g,false)
	}
	editor_r15_resize :: proc(g:^Game,width,height:i32) {
		rl.SetWindowSize(width,height)
		for _ in 0..<16 {
			paint(g,false)
			if rl.GetScreenWidth()==width && rl.GetScreenHeight()==height { return }
		}
		assert(rl.GetScreenWidth()==width && rl.GetScreenHeight()==height)
	}
	editor_r15_pointer :: proc(g:^Game,i:Editor_R15_Input) {
		assert(editor_open && editor_draft==editor_default())
		a,b:=ED_COLS*2+1,ED_COLS*2+6
		editor_r15_resize(g,800,600)
		// Actual click in the bar (near a floored valid x) must not paint.
		i.cursor(i.win,150,49)
		assert(editor_grid_at(editor_mouse_position())<0)
		editor_r15_press(g,i,true)
		editor_r15_press(g,i,false)
		assert(editor_undo.count==0 && editor_draft.cells[a]==.Empty)
		editor_r15_cursor(i,a)
		assert(editor_grid_at(editor_mouse_position())==a)
		editor_r15_press(g,i,true)
		assert(editor_draft.cells[a]==.Solid && editor_undo.count==1)

		// Pixel coordinate may now describe a different logical cell. A
		// held stroke must never draw a bridge into that new viewport.
		editor_r15_resize(g,960,540)
		editor_r15_cursor(i,b)
		assert(editor_grid_at(editor_mouse_position())==b)
		assert(editor_menu(g))
		paint(g,false)
		editor_r15_press(g,i,false)
		assert(editor_draft.cells[a]==.Solid && editor_draft.cells[b]==.Empty && editor_undo.count==1)
		for cell in a+1..<b { assert(editor_draft.cells[cell]==.Empty) }
		editor_r15_key(g,i,.Z)
		assert(editor_draft==editor_default() && editor_undo.count==0 && editor_redo.count==1)

		editor_r15_resize(g,720,900)
		i.cursor(i.win,435,172)
		assert(editor_grid_at(editor_mouse_position())<0)
		editor_r15_press(g,i,true)
		editor_r15_press(g,i,false)
		editor_r15_cursor(i,b)
		assert(editor_grid_at(editor_mouse_position())==b)
		editor_r15_press(g,i,true)
		editor_r15_press(g,i,false)
		assert(editor_draft.cells[b]==.Solid && editor_undo.count==1)
		editor_r15_key(g,i,.Z)
		assert(editor_draft==editor_default())

		// Deferred geometry has no user-approved endpoint after resize.
		editor_r15_key(g,i,.L)
		editor_r15_cursor(i,a)
		editor_r15_press(g,i,true)
		assert(editor_line_live)
		editor_r15_resize(g,960,720)
		editor_r15_cursor(i,b)
		editor_r15_press(g,i,false)
		assert(editor_draft==editor_default() && editor_undo.count==0 && !editor_line_live)
		editor_r15_key(g,i,.U)
		editor_r15_cursor(i,a)
		editor_r15_press(g,i,true)
		assert(editor_tide_live)
		editor_r15_resize(g,800,600)
		editor_r15_cursor(i,b)
		editor_r15_press(g,i,false)
		assert(editor_draft==editor_default() && editor_undo.count==0 && !editor_tide_live)
		fmt.println("PASS R15 Workshop #20: real letterboxed 800/960/720 portrait pointers, gutter misses, resize stops stroke without crossing, one undo, line and water previews cancel")
	}

	editor_r15_play :: proc(g:^Game, i:Editor_R15_Input,scale:u8) -> (level:Level,spawn:Player,proof:Editor_Proof,world:rl.Image) {
		pref:=ui_settings()
		pref.render_scale=scale
		assert(editor_open && !editor_job_busy())
		editor_r15_key(g,i,.T)
		assert(!editor_open && g.editor_room==1 && g.practice && g.mode==.Play && g.rec==nil)
		assert(world_scale_actual()==scale)
		w,h:=world_scale_dimensions()
		assert(w==W*i32(scale)/100 && h==H*i32(scale)/100)
		level,spawn=g.level,g.hero
		world=rl.LoadImageFromTexture(ui_target.texture)
		assert(rl.IsImageValid(world))
		k:=pref.keys[.Right]
		i.key(i.win,c.int(k),0,1,0)
		for n:=0; g.mode==.Play && n<750; n+=1 {
			input,_:=ui_controls(g,false)
			assert(input.axis==1)
			step(g,input)
			if n%90==0 && g.mode==.Play { paint(g,false); assert(world_scale_actual()==scale) }
		}
		i.key(i.win,c.int(k),0,0,0)
		assert(g.finished_run && g.serial==0)
		editor_job_flush()
		assert(editor_has_proof())
		proof=editor_certificate
		paint(g,false)
		editor_r15_key(g,i,.T)
		assert(editor_open)
		return
	}

	editor_r15_pixels_equal :: proc(a,b:rl.Image) -> bool {
		assert(rl.IsImageValid(a) && rl.IsImageValid(b) && a.width==W && a.height==H && b.width==W && b.height==H)
		assert(a.format==b.format && rl.GetPixelDataSize(W,H,a.format)>0)
		size:=int(rl.GetPixelDataSize(W,H,a.format))
		return bytes.equal((cast([^]u8)a.data)[:size],(cast([^]u8)b.data)[:size])
	}

	editor_r15_layers :: proc(g:^Game,i:Editor_R15_Input) {
		pref:=ui_settings()
		saved:=pref^
		defer { pref^=saved }
		pref.render_adaptive=false
		world_scale_override=0
		editor_start_copy(.Blank)
		editor_brush=.Solid
		editor_r15_resize(g,960,540)
		i.cursor(i.win,5,5)
		paint(g,false)
		pref.render_scale=100
		paint(g,false)
		full:=rl.LoadImageFromTexture(ui_target.texture)
		defer rl.UnloadImage(full)
		pref.render_scale=50
		paint(g,false)
		half:=rl.LoadImageFromTexture(ui_target.texture)
		defer rl.UnloadImage(half)
		assert(editor_r15_pixels_equal(full,half))
		filled:=0
		for y:i32=27; y<53; y+=2 {
			for x:i32=26; x<485; x+=2 {
				col:=rl.GetImageColor(full,x,H-1-y)
				if col.r>190 && col.g>190 && col.b>190 { filled+=1 }
			}
		}
		assert(filled>50 && rl.GetImageColor(full,30,H-1-120).a==255)
		fmt.println("PASS R15 Workshop #18: all native 1280x720 grid/text pixels identical with selected 50 and 100 percent world scales")

		first:=editor_draft
		unproved:=editor_serialize(&first,nil)
		defer delete(unproved)
		a,spawn_a,receipt_a,world_a:=editor_r15_play(g,i,50)
		defer rl.UnloadImage(world_a)
		b,spawn_b,receipt_b,world_b:=editor_r15_play(g,i,100)
		defer rl.UnloadImage(world_b)
		assert(!editor_r15_pixels_equal(world_a,world_b))
		assert(a==b && spawn_a==spawn_b && first==editor_draft)
		assert(receipt_a==receipt_b && receipt_a.len>0)
		assert(editor_replay(&first,receipt_b.tape[:receipt_b.len],receipt_b.checksum))
		da:=editor_serialize(&editor_draft,receipt_a.tape[:receipt_a.len])
		defer delete(da)
		db:=editor_serialize(&editor_draft,receipt_b.tape[:receipt_b.len])
		defer delete(db)
		after:=editor_serialize(&editor_draft,nil)
		defer delete(after)
		assert(da!=nil && bytes.equal(da,db) && unproved!=nil && bytes.equal(unproved,after))
		fmt.printf("PASS R15 Workshop #19: T + bound Right at 50/100 (640x360 / 1280x720), same geometry and %d exact replay inputs / JSON; independent replay succeeds\n",receipt_a.len)
	}
}

editor_verify_round15_hidden :: proc() {
	when ODIN_OS==.Linux {
		g:Game
		restart(&g)
		g.mode=.Menu
		editor_legacy_pending=false
		paint(&g,false)
		i:=editor_r15_keys()
		editor_r15_key(&g,i,.F2)
		editor_r15_pointer(&g,i)
		editor_r15_layers(&g,i)
	} else {
		fmt.println("Workshop render input fixture is available on Linux/GLFW.")
	}
}
