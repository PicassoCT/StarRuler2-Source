// Interpolates recorded world-space cursor positions. Each pair of samples
// shares its end tangent with the following segment.
const uint MAX_FLIGHT_POINTS = 128;

bool validFlightPoint(const vec3d& point) {
	// Written this way to reject NaN as well as infinities and out-of-world input.
	return point.x >= -1e7 && point.x <= 1e7
		&& point.y >= -1e7 && point.y <= 1e7
		&& point.z >= -1e7 && point.z <= 1e7;
}

quaterniond flightFacing(const vec3d& direction) {
	if(!validFlightPoint(direction) || direction.lengthSQ < 1e-12)
		return quaterniond();
	vec3d forward = direction.normalized();
	// The general fromVecToVec helper has no axis for exactly opposite vectors.
	// Compose yaw and pitch instead, including straight back, up and down.
	quaterniond yaw = quaterniond_fromAxisAngle(vec3d_up(), -atan2(forward.z, forward.x));
	quaterniond pitch = quaterniond_fromAxisAngle(vec3d_right(), -asin(clamp(forward.y, -1.0, 1.0)));
	quaterniond facing = yaw * pitch;
	facing.normalize();
	return facing;
}

class FlightPath {
	array<vec3d> points;

	// Keep the endpoints and the sharpest bends when a long flight fills the buffer.
	bool record(const vec3d& position) {
		if(!validFlightPoint(position)) return false;
		if(points.length != 0 && points.last.distanceToSQ(position) < 0.0001) return true;
		if(points.length >= MAX_FLIGHT_POINTS) {
			uint least = points.length;
			double best = 1e30;
			for(uint i = 1; i < points.length; ++i) {
				vec3d next = i+1 < points.length ? points[i+1] : position;
				vec3d chord = next - points[i-1];
				// Removing an out-and-back apex must not leave a route that
				// its own decoder rejects as consecutive duplicate points.
				if(chord.lengthSQ < 0.0001) continue;
				vec3d offset = points[i] - points[i-1];
				double t = clamp(offset.dot(chord) / max(chord.lengthSQ, 1e-12), 0.0, 1.0);
				double error = (offset - chord*t).lengthSQ + chord.lengthSQ*0.000001;
				if(error < best) {
					best = error;
					least = i;
				}
			}
			if(least < points.length) {
				points.removeAt(least);
			}
			else {
				// Alternating A/B samples have no removable single vertex.
				// Remove a whole excursion only if its outer neighbours join.
				for(uint i = 1; i+1 < points.length; ++i) {
					vec3d next = i+2 < points.length ? points[i+2] : position;
					if(points[i-1].distanceToSQ(next) >= 0.0001) {
						least = i;
						break;
					}
				}
				if(least == points.length) return false;
				points.removeAt(least);
				points.removeAt(least);
			}
		}
		points.insertLast(position);
		return true;
	}

	void controls(uint i, vec3d& a, vec3d& b, vec3d& c, vec3d& d) const {
		if(points.length == 0) {
			a = b = c = d = vec3d();
			return;
		}
		if(i >= points.length-1) {
			a = b = c = d = points.last;
			return;
		}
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
		t = clamp(t, 0.0, 1.0);
		double u = 1.0-t;
		return a*(u*u*u)+b*(3.0*u*u*t)+c*(3.0*u*t*t)+d*(t*t*t);
	}
	vec3d direction(uint i, double t) const {
		vec3d a,b,c,d;
		controls(i,a,b,c,d);
		t = clamp(t, 0.0, 1.0);
		double u = 1.0-t;
		vec3d v = (b-a)*(u*u)+(c-b)*(2.0*u*t)+(d-c)*(t*t);
		if(v.lengthSQ < 1e-10) v = d-a;
		if(v.lengthSQ < 1e-10) return vec3d_front();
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
		array<vec3d> decoded;
		for(uint i=0; i<root.size(); ++i) {
			auto@ p = root[i];
			if(!p.isArray() || p.size() != 3) return false;
			for(uint j=0; j<3; ++j)
				if(!p[j].isNumber()) return false;
			vec3d v(p[0].getNumber(),p[1].getNumber(),p[2].getNumber());
			if(!validFlightPoint(v)) return false;
			if(i != 0 && decoded[i-1].distanceToSQ(v) < 0.0001) return false;
			decoded.insertLast(v);
		}
		// A rejected file or order must not leave a partially replaced live route.
		points = decoded;
		return true;
	}
};
