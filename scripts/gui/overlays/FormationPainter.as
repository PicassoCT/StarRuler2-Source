import elements.BaseGuiElement;
import elements.GuiButton;
import elements.GuiDropdown;
import elements.GuiTextbox;
import elements.GuiText;
import elements.GuiSkinElement;
import formation_paint;
import formation_presets;
import flight_path;
import navigation.SplineCamera;
import ship_groups;

interface FormationView : IGuiElement {
	bool update(double time);
	bool isOpen();
	void close();
	Camera@ get_view();
};

FormationView@ createPainter(IGuiElement@ parent, Ship@ leader, Camera@ overview) {
	return Painter(parent,leader,overview);
}

Color brushColor(const string& design) {
	uint key = 5381;
	for(uint i = 0; i < design.length; ++i)
		key = key*33 + design[i];
	Colorf color;
	color.fromHSV(float(key % 360), 0.68f, 1.f);
	return Color(color);
}

class Painter : BaseGuiElement, FormationView {
	Ship@ leader;
	Camera@ overview;
	PaintLayout travel, arrival;
	bool editingArrival = false;
	int layer = PAINT_LAYERS/2, lastCell = -1;
	array<int> volume;
	array<string> brushes;
	array<Color> colorsByType;
	GuiSkinElement@ tools;
	GuiButton@ travelButton, arrivalButton, nextSlice, prevSlice, saveButton, loadButton, flightButton, closeButton;
	GuiDropdown@ designs, presets;
	GuiTextbox@ title;
	GuiText@ sliceLabel, hint;
	string travelName, arrivalName;
	SplineCamera pilot;
	FlightPath road;
	bool flying = false;
	bool needsMovement = false;
	bool pathTooDense = false;
	bool recenterFlight = false;
	vec2i previousMouse;
	vec3d cursor;
	array<bool> held(6,false);
	double sampleSpacing = 1;

	Painter(IGuiElement@ parent, Ship@ ship, Camera@ cam) {
		@leader = ship;
		@overview = cam;
		super(parent, Alignment_Fill());
		@tools = GuiSkinElement(this,recti_area(8,32,225,342),SS_PlainOverlay);
		@travelButton = GuiButton(tools,recti_area(8,8,102,30),"On the move");
		@arrivalButton = GuiButton(tools,recti_area(114,8,103,30),"On arrival");
		travelButton.toggleButton = true;
		arrivalButton.toggleButton = true;
		@designs = GuiDropdown(tools,recti_area(8,47,181,28));
		for(uint i=0; i<leader.owner.designCount; ++i) {
			const Design@ d = leader.owner.designs[i];
			if(d is null || !d.hasTag(ST_IsSupport) || d.hasTag(ST_Satellite)) continue;
			string name = paintDesignName(d);
			if(brushes.find(name) < 0) { brushes.insertLast(name); designs.addItem(name); }
		}
		if(brushes.length > 0) designs.selected = 0;
		@prevSlice = GuiButton(tools,recti_area(8,83,36,26),"<");
		@sliceLabel = GuiText(tools,recti_area(48,83,125,26));
		sliceLabel.horizAlign = 0.5;
		@nextSlice = GuiButton(tools,recti_area(180,83,37,26),">");
		@title = GuiTextbox(tools,recti_area(8,123,132,28));
		title.emptyText = "Preset name";
		@saveButton = GuiButton(tools,recti_area(144,123,73,28),"Save");
		@presets = GuiDropdown(tools,recti_area(8,157,132,28));
		@loadButton = GuiButton(tools,recti_area(144,157,73,28),"Load");
		@hint = GuiText(tools,recti_area(8,197,209,52),"Paint with LMB. Erase with RMB.\nScroll to change slice.");
		hint.wordWrap = true;
		@flightButton = GuiButton(tools,recti_area(8,252,209,32),"Fly command path");
		@closeButton = GuiButton(tools,recti_area(8,295,209,30),"Close");
		refreshPresets();
		refresh();
		updateAbsolutePosition();
		setGuiFocus(this);
	}

	PaintLayout@ layout() { if(editingArrival) return arrival; return travel; }
	void refresh() {
		auto@ current = layout();
		current.fill(volume);
		colorsByType.length = current.types.length+1;
		for(uint i = 0; i < current.types.length; ++i)
			colorsByType[i+1] = brushColor(current.types[i]);
		travelButton.pressed = !editingArrival;
		arrivalButton.pressed = editingArrival;
		string where = layer == 0 ? "  Aft" : (layer == PAINT_LAYERS-1 ? "  Fore" : "");
		sliceLabel.text = "Slice "+(layer+1)+" / "+PAINT_LAYERS+where;
	}
	void refreshPresets() {
		presets.clearItems();
		auto@ list = listPaintPresets();
		for(uint i=0; i<list.length; ++i) presets.addItem(list[i]);
		if(list.length != 0) presets.selected = 0;
		loadButton.disabled = list.length == 0;
	}

	Camera@ get_view() { if(flying) return pilot.camera; return null; }
	bool isOpen() { return parent !is null; }
	void close() {
		if(flying) endFlight(false);
		if(isAncestorOf(getGuiFocus())) setGuiFocus(parent);
		remove();
	}
	bool objectInteraction(Object& obj, uint button, bool dbl) { return true; }

	int side() const { return clamp((min(size.x-265,size.y-82))/PAINT_SIDE,8,46); }
	vec2i gridOrigin() const {
		int total = side()*PAINT_SIDE;
		return AbsolutePosition.topLeft+vec2i(242+max(0,(size.x-250-total)/2),max(34,(size.y-total)/2));
	}
	void stroke(vec2i mouse, int id) {
		vec2i pos = mouse-gridOrigin();
		int s = side(), extent = PAINT_SIDE*s;
		if(pos.x < 0 || pos.y < 0 || pos.x >= extent || pos.y >= extent) { lastCell=-1; return; }
		int x = pos.x/s, y = PAINT_SIDE-1-pos.y/s, cell = y*PAINT_SIDE+x;
		int from = lastCell < 0 ? cell : lastCell;
		int fx = from%PAINT_SIDE, fy = from/PAINT_SIDE;
		int steps = max(1,max(abs(x-fx),abs(y-fy)));
		auto@ p = layout();
		for(int i=1; i<=steps; ++i) {
			int xx=(fx*(steps-i)+x*i+steps/2)/steps, yy=(fy*(steps-i)+y*i+steps/2)/steps;
			p.cells[layer*PAINT_AREA+yy*PAINT_SIDE+xx]=id;
		}
		lastCell = cell;
		refresh();
	}

	bool onMouseEvent(const MouseEvent& e, IGuiElement@ source) override {
		if(flying) return true;
		if(e.type == MET_Button_Up) { lastCell=-1; return true; }
		if(source !is this || tools.absolutePosition.isWithin(mousePos)) { lastCell=-1; return true; }
		if(e.type == MET_Scrolled) { layer=clamp(layer+e.y,0,PAINT_LAYERS-1); lastCell=-1; refresh(); }
		if(e.type == MET_Button_Down || e.type == MET_Moved) {
			bool erase = e.type == MET_Button_Down ? e.button==1 : mouseRight;
			bool paint = e.type == MET_Button_Down ? e.button==0 : mouseLeft;
			if(erase) stroke(mousePos,0);
			else if(paint && designs.selected >= 0) {
				int brush=layout().typeFor(brushes[designs.selected],true);
				if(brush > 0) stroke(mousePos,brush);
			}
		}
		return true;
	}

	bool onGuiEvent(const GuiEvent& e) override {
		if(e.type != GUI_Clicked) return BaseGuiElement::onGuiEvent(e);
		lastCell = -1;
		if(e.caller is travelButton || e.caller is arrivalButton) {
			if(editingArrival) arrivalName=title.text; else travelName=title.text;
			editingArrival = e.caller is arrivalButton;
			title.text = editingArrival ? arrivalName : travelName;
			refresh();
		} else if(e.caller is prevSlice || e.caller is nextSlice) {
			layer=clamp(layer+(e.caller is nextSlice ? 1 : -1),0,PAINT_LAYERS-1);
			refresh();
		} else if(e.caller is saveButton) {
			if(!validPaintPresetName(title.text)) {
				hint.text = "Name: 1–96 bytes.\nNo control characters.";
				return true;
			}
			bool ok=savePaintPreset(title.text,layout());
			hint.text = ok ? "Preset saved." : "Could not save preset.\nPainting kept in editor.";
			if(ok) {
				refreshPresets();
				for(uint i=0;i<presets.itemCount;++i)
					if(presets.getItem(i)==title.text) presets.selected=i;
			}
		} else if(e.caller is loadButton && presets.selected >= 0) {
			auto@ preset=loadPaintPreset(presets.getItem(presets.selected));
			if(preset !is null) {
				layout().decode(preset.layout.encode());
				title.text=preset.name;
				refresh();
				hint.text="Preset loaded.";
			}
			else {
				refreshPresets();
				hint.text="Could not load preset.\nPainting kept in editor.";
			}
		} else if(e.caller is closeButton) close();
		else if(e.caller is flightButton) beginFlight();
		return true;
	}

	void draw() override {
		if(flying) { drawFlight(); return; }
		drawRectangle(AbsolutePosition,Color(0x061022cf));
		vec2i origin=gridOrigin();
		int s=side();
		auto@ p=layout();
		for(int y=0;y<PAINT_SIDE;++y) for(int x=0;x<PAINT_SIDE;++x) {
			int n=layer*PAINT_AREA+y*PAINT_SIDE+x;
			recti tile=recti_area(origin+vec2i(x,PAINT_SIDE-1-y)*s,vec2i(s-1));
			Color c=Color(0x233244ff);
			if(volume[n]>0) {
				c=colorsByType[volume[n]];
				if(p.cells[n]==0) c.a=105;
			}
			drawRectangle(tile,c);
			if(x==PAINT_HALF && y==PAINT_HALF)
				drawRectangle(recti_centered(tile.center,vec2i(4)),colors::White);
		}
		// A second, oblique view exposes the depth and intersections of all slices.
		vec2i o=AbsolutePosition.topLeft+vec2i(116,min(size.y-75,443));
		for(int k=0;k<PAINT_LAYERS;++k) for(int i=0;i<PAINT_AREA;++i) {
			int id=volume[k*PAINT_AREA+i];
			if(id==0) continue;
			vec2i projected=o+vec2i((i%PAINT_SIDE-PAINT_HALF)*10+(k-4)*6,
				-(i/PAINT_SIDE-PAINT_HALF)*9-(k-4)*4);
			drawRectangle(recti_centered(projected,vec2i(7)),colorsByType[id]);
		}
		BaseGuiElement::draw();
		if(designs.selected >= 0)
			drawRectangle(recti_area(tools.absolutePosition.topLeft+vec2i(195,51),vec2i(19)),brushColor(brushes[designs.selected]));
	}

	void beginFlight() {
		previousMouse=mousePos;
		flying=true;
		needsMovement = false;
		pathTooDense = false;
		recenterFlight = false;
		for(uint i=0;i<held.length;++i) held[i]=false;
		tools.visible=false;
		setGuiFocus(this);
		cursor=leader.position;
		road.points.length=0;
		road.points.insertLast(cursor);
		sampleSpacing=max(3.0,leader.radius*0.6);
		pilot.setPose(cursor, overview.facing, overview.up);
		mousePos=screenSize/2;
	}
	void endFlight(bool commit) {
		if(commit) {
			double gap=cursor.distanceTo(road.points.last);
			if(gap > 0.01 && !road.record(cursor)) {
				pathTooDense = true;
				return;
			}
			if(road.points.length < 2) {
				needsMovement = true;
				return;
			}
			leader.flyFormation(road.encode(),travel.encode(),arrival.encode(),pilot.camera.facing);
		}
		flying=false;
		for(uint i=0;i<held.length;++i) held[i]=false;
		tools.visible=true;
		mousePos=previousMouse;
		if(commit) close();
	}
	bool update(double time) {
		if(!leader.valid || leader.owner !is playerEmpire) return false;
		if(!flying) return true;
		if(!windowFocused || !isAncestorOf(getGuiFocus())) {
			for(uint i=0;i<held.length;++i) held[i]=false;
			recenterFlight = true;
			return true;
		}
		Camera@ cam=pilot.camera;
		vec2i center=screenSize/2, delta=mousePos-center;
		if(recenterFlight) {
			// Alt-Tab and other focus changes move the desktop pointer. Do not
			// turn the flight camera by that unrelated pointer displacement.
			mousePos=center;
			recenterFlight=false;
			return true;
		}
		if(delta!=vec2i()) {
			cam.yaw(-delta.x*0.0025,true);
			cam.pitch(delta.y*0.0025,true);
			mousePos=center;
		}
		vec3d v;
		if(held[0]) v+=cam.facing;
		if(held[1]) v-=cam.facing;
		if(held[2]) v+=cam.right;
		if(held[3]) v-=cam.right;
		if(held[4]) v+=cam.up;
		if(held[5]) v-=cam.up;
		if(v.lengthSQ > 0.001) {
			needsMovement = false;
			cursor+=v.normalized(sampleSpacing*(shiftKey?25.0:7.0)*min(time,0.1));
			cursor.x=clamp(cursor.x,-1e7,1e7);
			cursor.y=clamp(cursor.y,-1e7,1e7);
			cursor.z=clamp(cursor.z,-1e7,1e7);
			cam.move_abs(cursor-cam.finalLookAt);
			cam.snapTranslation();
			if(road.points.last.distanceTo(cursor) >= sampleSpacing) pathTooDense=!road.record(cursor);
		}
		return true;
	}
	bool onKeyEvent(const KeyboardEvent& e, IGuiElement@ source) override {
		if(e.type==KET_Key_Typed) return true;
		bool down=e.type==KET_Key_Down;
		if(e.key==KEY_ESC) {
			if(!down) { if(flying) endFlight(false); else close(); }
			return true;
		}
		// Keep object commands and overview hotkeys out of the modal painter.
		if(!flying) return true;
		if(e.key==KEY_ENTER) { if(!down) endFlight(true); return true; }
		const array<int> keys={KEY_W,KEY_S,KEY_A,KEY_D,KEY_E,KEY_Q};
		int index=keys.find(e.key);
		if(index>=0) held[index]=down;
		return true;
	}
	void drawFlight() {
		vec2i mid=screenSize/2;
		drawLine(mid-vec2i(7,0),mid+vec2i(7,0),colors::White);
		drawLine(mid-vec2i(0,7),mid+vec2i(0,7),colors::White);
		const Font@ ft=skin.getFont(FT_Normal);
		ft.draw(pos=recti_area(10,86,screenSize.x-20,32),text="WASD fly   Q/E down/up   Shift boost   Mouse look   Enter issue order   Esc back",horizAlign=0.5,color=colors::White,stroke=colors::Black);
		if(needsMovement)
			ft.draw(pos=recti_area(10,114,screenSize.x-20,32),text="Fly from the starting point to draw a path.",horizAlign=0.5,color=colors::White,stroke=colors::Black);
		else if(pathTooDense)
			ft.draw(pos=recti_area(10,114,screenSize.x-20,32),text="Path is too tightly folded. Fly farther to finish, or press Esc to redraw.",horizAlign=0.5,color=colors::White,stroke=colors::Black);
		for(uint i=0;i+1<road.points.length;++i) {
			vec3d prev=road.points[i];
			for(uint j=1;j<=4;++j) {
				vec3d next=road.sample(i,double(j)/4.0);
				if((prev-cursor).dot(pilot.camera.facing)>1.0 && (next-cursor).dot(pilot.camera.facing)>1.0) {
					vec2i a=vec2i(vec2d(pilot.camera.screenPos(prev))/uiScale);
					vec2i b=vec2i(vec2d(pilot.camera.screenPos(next))/uiScale);
					drawLine(a,b,Color(0x5ad6f6cc),2);
				}
				prev=next;
			}
		}
	}
};
