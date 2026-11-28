import orders.Order;
import flight_path;
import formation_paint;

const uint subdivisions = 8;

tidy class PaintedFlightOrder : Order {
	FlightPath@ road;
	string travel, arrival;
	quaterniond exitFacing;
	uint step = 1;
	int moveId = -1;
	bool started = false;

	PaintedFlightOrder(FlightPath@ path, string travel, string arrival, vec3d look) {
		@road = path;
		this.travel = travel;
		this.arrival = arrival;
		exitFacing = flightFacing(look);
	}
	PaintedFlightOrder(SaveFile& file) {
		Order::load(file);
		@road = FlightPath();
		string data;
		file >> data >> travel >> arrival >> exitFacing >> step >> moveId >> started;
		PaintLayout moving, stationary;
		double facingNorm = exitFacing.dot(exitFacing);
		if(!road.decode(data) || !moving.decode(travel) || !stationary.decode(arrival)
				|| step == 0 || step > (road.points.length-1)*subdivisions
				|| !(facingNorm > 1e-12 && facingNorm < 1e12)) {
			road.points.length = 0;
			return;
		}
		exitFacing.normalize();
	}
	void save(SaveFile& file) override {
		Order::save(file);
		file << road.encode() << travel << arrival << exitFacing << step << moveId << started;
	}
	OrderType get_type() override { return OT_PaintedFlight; }
	string get_name() override { return "Formation flight"; }
	bool get_hasMovement() override { return true; }
	vec3d getMoveDestination(const Object& obj) override {
		if(road is null || road.points.length < 2) return obj.position;
		return road.points.last;
	}

	OrderStatus tick(Object& obj, double time) override {
		Ship@ ship = cast<Ship>(obj);
		if(ship is null || !obj.hasMover || road is null || road.points.length < 2) return OS_COMPLETED;
		uint last = (road.points.length-1)*subdivisions;
		if(step == 0 || step > last) return OS_COMPLETED;
		if(!started) {
			obj.applyPaintedFormation(travel);
			started = true;
		}
		uint segment = (step-1)/subdivisions;
		double t = double((step-1)%subdivisions+1)/subdivisions;
		vec3d position = road.sample(segment,t);
		double lookahead = max(obj.radius*0.5, obj.velocity.length*0.35);
		while(step < last && obj.position.distanceTo(position) < lookahead) {
			++step;
			segment = (step-1)/subdivisions;
			t = double((step-1)%subdivisions+1)/subdivisions;
			position = road.sample(segment,t);
			moveId = -1;
		}
		ship.formationDest = flightFacing(road.direction(segment,t));
		if(!obj.moveTo(position,moveId,false,false)) return OS_BLOCKING;
		if(step != last) {
			++step;
			moveId = -1;
			return OS_BLOCKING;
		}
		ship.formationDest = exitFacing;
		obj.setRotation(exitFacing);
		obj.applyPaintedFormation(arrival);
		return OS_COMPLETED;
	}
};
