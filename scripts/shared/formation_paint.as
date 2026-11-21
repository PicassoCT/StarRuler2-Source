// Fleet-local coordinates. The spine runs aft to fore, with nine perpendicular paint planes.
const int PAINT_SIDE = 11, PAINT_LAYERS = 9, PAINT_HALF = PAINT_SIDE / 2;
const int PAINT_AREA = PAINT_SIDE * PAINT_SIDE;
const int PAINT_CELLS = PAINT_AREA * PAINT_LAYERS;
const int PAINT_TYPES = 24;
const double PAINT_STEP = 0.105;

class PaintLayout {
	array<int> cells(PAINT_CELLS, 0);
	array<string> types;
	array<int> bends(4, 0); // lateral and vertical displacement of each inner Bezier control

	int typeFor(const string& name, bool add = false) {
		int index = types.find(name);
		if(index < 0 && add && types.length < PAINT_TYPES && name.length > 0 && name.length <= 255) {
			index = types.length;
			types.insertLast(name);
		}
		return index + 1;
	}

	vec3d control(int i) const {
		if(i == 0) return vec3d_front(-0.72);
		if(i == 3) return vec3d_front(0.72);
		return vec3d_front(i == 1 ? -0.24 : 0.24)
			+ vec3d_right(bends[(i-1)*2] * 0.085) + vec3d_up(bends[(i-1)*2+1] * 0.085);
	}

	vec3d spine(double t) const {
		double u = 1.0 - t;
		return control(0)*(u*u*u) + control(1)*(3.0*u*u*t)
			+ control(2)*(3.0*u*t*t) + control(3)*(t*t*t);
	}

	vec3d tangent(double t) const {
		double u = 1.0 - t;
		return ((control(1)-control(0))*(u*u) + (control(2)-control(1))*(2.0*u*t)
			+ (control(3)-control(2))*(t*t)).normalized();
	}

	vec3d point(double x, double y, double layer) const {
		double t = layer / double(PAINT_LAYERS-1);
		vec3d forward = tangent(t);
		vec3d right = vec3d_up().cross(forward).normalized();
		vec3d up = forward.cross(right);
		return spine(t) + (right*x + up*y)*PAINT_STEP;
	}

	// Fixed-size, printable grid followed by byte-length-prefixed UTF-8 design names.
	// Both disk presets and network orders use this versioned representation.
	string encode() const {
		string data = "P1";
		data.resize(6+PAINT_CELLS);
		for(uint i=0; i<4; ++i)
			data[2+i] = uint8(71+bends[i]);
		for(int i=0; i<PAINT_CELLS; ++i)
			data[6+i] = uint8(65+cells[i]);
		for(uint i=0; i<types.length; ++i) {
			string len = "AA";
			len[0] = uint8(65+(types[i].length / 16));
			len[1] = uint8(65+(types[i].length % 16));
			data += len + types[i];
		}
		return data;
	}

	// Decode into a fresh layout. Callers replace the live layout only on success.
	bool decode(const string& data) {
		const uint header = 6 + PAINT_CELLS;
		if(data.length < header || data.length > header+PAINT_TYPES*257 || data.substr(0,2) != "P1")
			return false;
		for(uint i=0; i<4; ++i) {
			bends[i] = int(data[2+i])-71;
			if(abs(bends[i]) > 6) return false;
		}
		types.length = 0;
		uint pos = header;
		while(pos < data.length) {
			if(pos+2 > data.length || types.length >= PAINT_TYPES) return false;
			int hi = int(data[pos])-65, lo = int(data[pos+1])-65;
			if(hi < 0 || hi > 15 || lo < 0 || lo > 15) return false;
			uint len = hi*16 + lo;
			pos += 2;
			if(len == 0 || pos+len > data.length) return false;
			string name = data.substr(pos, len);
			if(types.find(name) >= 0) return false;
			types.insertLast(name);
			pos += len;
		}
		for(int i=0; i<PAINT_CELLS; ++i) {
			int id = int(data[6+i])-65;
			if(id < 0 || id > int(types.length)) return false;
			cells[i] = id;
		}
		return true;
	}

	// Join each painted cell to its nearest same-colour cell on the next painted
	// slice. Trace both ways to preserve branches when the silhouette widens.
	void bridge(const array<vec2i>& from, const array<vec2i>& to, int first, int last,
				array<int>& volume, int id) const {
		for(uint i=0; i<from.length; ++i) {
			uint best = 0;
			int bestDist = 10000;
			for(uint j=0; j<to.length; ++j) {
				vec2i delta = to[j] - from[i];
				int dist = delta.x*delta.x + delta.y*delta.y;
				if(dist < bestDist) { best = j; bestDist = dist; }
			}
			int steps = abs(last-first);
			for(int j=1; j<steps; ++j) {
				int x = (from[i].x*(steps-j)+to[best].x*j+steps/2)/steps;
				int y = (from[i].y*(steps-j)+to[best].y*j+steps/2)/steps;
				int k = first + (last>first ? j : -j);
				int index = k*PAINT_AREA+y*PAINT_SIDE+x;
				if(volume[index] == 0) volume[index] = id;
			}
		}
	}

	void fill(array<int>& volume) const {
		volume = cells;
		for(int id=1; id<=int(types.length); ++id) {
			int last = -1;
			array<vec2i> previous, current;
			for(int k=0; k<PAINT_LAYERS; ++k) {
				current.length = 0;
				for(int i=0; i<PAINT_AREA; ++i)
					if(cells[k*PAINT_AREA+i] == id)
						current.insertLast(vec2i(i%PAINT_SIDE,i/PAINT_SIDE));
				if(current.length == 0) continue;
				if(last >= 0 && k-last > 1) {
					bridge(previous,current,last,k,volume,id);
					bridge(current,previous,k,last,volume,id);
				}
				previous = current;
				last = k;
			}
		}
	}

	vec3d cellPoint(int index) const {
		return point(index%PAINT_SIDE-PAINT_HALF, (index/PAINT_SIDE)%PAINT_SIDE-PAINT_HALF, index/PAINT_AREA);
	}
};

string paintDesignName(const Design@ design) {
	if(design.original !is null)
		return design.original.name;
	return design.name;
}
