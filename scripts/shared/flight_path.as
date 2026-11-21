// Interpolates recorded world-space cursor positions. Each pair of samples
// shares its end tangent with the following segment.
const uint MAX_FLIGHT_POINTS = 128;
class FlightPath {
	array<vec3d> points;

	// Keep the endpoints and the sharpest bends when a long flight fills the buffer.
	void record(const vec3d& position) {
		if(points.length >= MAX_FLIGHT_POINTS) {
			uint least = 1;
			double best = 1e30;
			for(uint i = 1; i+1 < points.length; ++i) {
				vec3d chord = points[i+1] - points[i-1];
				vec3d offset = points[i] - points[i-1];
				double t = clamp(offset.dot(chord) / max(chord.lengthSQ, 1e-12), 0.0, 1.0);
				double error = (offset - chord*t).lengthSQ + chord.lengthSQ*0.000001;
				if(error < best) {
					best = error;
					least = i;
				}
			}
			points.removeAt(least);
		}
		points.insertLast(position);
	}

	void controls(uint i, vec3d& a, vec3d& b, vec3d& c, vec3d& d) const {
		a = points[i]; d = points[i+1];
		vec3d before = i == 0 ? a : points[i-1];
		vec3d after = i+2 >= points.length ? d : points[i+2];
		// Limit handles to the current segment so unevenly spaced samples
		// cannot send the fitted curve far past a tight turn.
		double handle = a.distanceTo(d)/3.0;
		b = a + (d-before).normalized(handle);
		c = d - (after-a).normalized(handle);
	}
	vec3d sample(uint i, double t) const {
		vec3d a,b,c,d;
		controls(i,a,b,c,d);
		double u = 1.0-t;
		return a*(u*u*u)+b*(3.0*u*u*t)+c*(3.0*u*t*t)+d*(t*t*t);
	}
	vec3d direction(uint i, double t) const {
		vec3d a,b,c,d;
		controls(i,a,b,c,d);
		double u = 1.0-t;
		vec3d v = (b-a)*(u*u)+(c-b)*(2.0*u*t)+(d-c)*(t*t);
		if(v.lengthSQ < 1e-10) v = d-a;
		return v.normalized();
	}

	string encode() const {
		JSONTree tree;
		auto@ root = tree.root.makeArray();
		for(uint i=0; i<points.length; ++i) {
			auto@ p = root.pushBack().makeArray();
			p.pushBack() = points[i].x;
			p.pushBack() = points[i].y;
			p.pushBack() = points[i].z;
		}
		return tree.toString();
	}
	bool decode(const string& data) {
		if(data.length > 20000) return false;
		JSONTree tree;
		tree.parse(data);
		auto@ root = tree.root;
		if(!root.isArray() || root.size() < 2 || root.size() > MAX_FLIGHT_POINTS) return false;
		points.length = 0;
		for(uint i=0; i<root.size(); ++i) {
			auto@ p = root[i];
			if(!p.isArray() || p.size() != 3) return false;
			for(uint j=0; j<3; ++j) {
				if(!p[j].isNumber() || !(abs(p[j].getNumber()) <= 1e7)) return false;
			}
			vec3d v(p[0].getNumber(),p[1].getNumber(),p[2].getNumber());
			if(i != 0 && points[i-1].distanceToSQ(v) < 0.0001) return false;
			points.insertLast(v);
		}
		return true;
	}
};
