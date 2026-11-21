import orders.Order;
import flight_path;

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
		exitFacing = quaterniond_fromVecToVec(vec3d_front(),look.normalized(),vec3d_up());
	}
	PaintedFlightOrder(SaveFile& file) {
		Order::load(file);
		@road = FlightPath();
		string data;
		file >> data >> travel >> arrival >> exitFacing >> step >> moveId >> started;
		road.decode(data);
	}
	void save(SaveFile& file) override {
		Order::save(file);
		file << road.encode() << travel << arrival << exitFacing << step << moveId << started;
	}
	OrderType get_type() override { return OT_PaintedFlight; }
	string get_name() override { return "Formation flight"; }
	bool get_hasMovement() override { return true; }
	vec3d getMoveDestination(const Object& obj) override { return road.points.last; }

	OrderStatus tick(Object& obj, double time) override {
		Ship@ ship = cast<Ship>(obj);
		if(ship is null || !obj.hasMover || road.points.length < 2) return OS_COMPLETED;
		if(!started) {
			obj.applyPaintedFormation(travel);
			started = true;
		}
		uint last = (road.points.length-1)*subdivisions;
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
		ship.formationDest = quaterniond_fromVecToVec(vec3d_front(),road.direction(segment,t),vec3d_up());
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
