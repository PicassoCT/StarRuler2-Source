// Independent viewpoint for a first-person ride. The galaxy camera keeps its
// own orbit, zoom and object lock while this camera is active.
class SplineCamera {
	Camera camera;

	void sample(const vec3d& a, const vec3d& b, const vec3d& c, const vec3d& d,
			double progress, const vec3d& upHint) {
		double t = clamp(progress, 0.0, 1.0), u = 1.0-t;
		vec3d eye = a*(u*u*u) + b*(3.0*u*u*t) + c*(3.0*u*t*t) + d*(t*t*t);
		vec3d direction = (b-a)*(u*u) + (c-b)*(2.0*u*t) + (d-c)*(t*t);
		// Repeated end points are valid control points. Use the first
		// non-zero limiting direction, or retain orientation on a point.
		if(direction.lengthSQ < 1e-12) {
			direction = (c-b)-(b-a);
			direction = direction*u + ((d-c)-(c-b))*t;
			if(t >= 1.0) direction *= -1.0;
			if(direction.lengthSQ < 1e-12) direction = d-a;
		}
		setPose(eye, direction, upHint);
	}

	void setPose(const vec3d& eye, vec3d direction, const vec3d& upHint) {
		if(direction.lengthSQ >= 1e-12) {
			direction.normalize();
			vec3d desiredUp = upHint - direction*direction.dot(upHint);
			if(desiredUp.lengthSQ < 1e-8) {
				vec3d previous = camera.up;
				desiredUp = previous - direction*direction.dot(previous);
			}
			camera.resetRotation();
			camera.abs_yaw_to(atan2(direction.z,direction.x), true);
			camera.pitch(-asin(clamp(direction.y,-1.0,1.0)), true);
			if(desiredUp.lengthSQ >= 1e-8) {
				vec3d up = camera.up;
				camera.roll(atan2(direction.dot(up.cross(desiredUp)), up.dot(desiredUp)), true);
			}
		}
		camera.radius = 0.0;
		camera.move_abs(eye-camera.finalLookAt);
		camera.snapTranslation();
	}
};
