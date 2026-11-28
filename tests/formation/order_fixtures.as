// Focused component doubles. They record orders and typed save fields; they do
// not simulate native movement, network transport, or the game's save format.
class SaveFile {
	array<string> strings;
	array<quaterniond> rotations;
	array<uint> uints;
	array<int> ints;
	array<bool> bools;
	uint si=0, qi=0, ui=0, ii=0, bi=0;
	SaveFile& opShl(const string& value) { strings.insertLast(value); return this; }
	SaveFile& opShl(const quaterniond& value) { rotations.insertLast(value); return this; }
	SaveFile& opShl(uint value) { uints.insertLast(value); return this; }
	SaveFile& opShl(int value) { ints.insertLast(value); return this; }
	SaveFile& opShl(bool value) { bools.insertLast(value); return this; }
	SaveFile& opShr(string& out value) { value=strings[si++]; return this; }
	SaveFile& opShr(quaterniond& out value) { value=rotations[qi++]; return this; }
	SaveFile& opShr(uint& out value) { value=uints[ui++]; return this; }
	SaveFile& opShr(int& out value) { value=ints[ii++]; return this; }
	SaveFile& opShr(bool& out value) { value=bools[bi++]; return this; }
}
class Object {
	vec3d position, velocity;
	double radius=1;
	bool hasMover=true, movementComplete=false;
	quaterniond rotation;
	array<string> applied;
	array<vec3d> destinations;
	void applyPaintedFormation(const string& layout) { applied.insertLast(layout); }
	bool moveTo(const vec3d& target,int& id,bool stop,bool rotate) {
		destinations.insertLast(target); id=42;
		if(movementComplete) position=target;
		return movementComplete;
	}
	void setRotation(const quaterniond& facing) { rotation=facing; }
}
class Ship : Object { quaterniond formationDest; }
enum OrderType { OT_INVALID, OT_PaintedFlight };
enum OrderStatus { OS_BLOCKING, OS_NONBLOCKING, OS_COMPLETED };
class Order {
	void load(SaveFile& file) {}
	void save(SaveFile& file) {}
	OrderType get_type() { return OT_INVALID; }
	string get_name() { return "Fixture"; }
	bool get_hasMovement() { return false; }
	vec3d getMoveDestination(const Object& obj) { return obj.position; }
	OrderStatus tick(Object& obj,double time) { return OS_COMPLETED; }
}
