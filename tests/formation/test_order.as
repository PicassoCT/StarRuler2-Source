PaintedFlightOrder@ orderFixture() {
	FlightPath road; road.record(vec3d()); road.record(vec3d(-100,0,0));
	PaintLayout travel,arrival;
	travel.typeFor("Escort",true); travel.cells[0]=1;
	arrival.typeFor("Escort",true); arrival.cells[5]=1;
	return PaintedFlightOrder(road,travel.encode(),arrival.encode(),vec3d_up());
}

void test_order_travel_and_arrival_phases() {
	PaintedFlightOrder@ order=orderFixture();
	Ship ship; ship.movementComplete=true;
	for(uint i=0;i<subdivisions;++i) {
		OrderStatus status=order.tick(ship,0.1);
		require(status==(i+1==subdivisions ? OS_COMPLETED : OS_BLOCKING),"order completion at final point");
		// The game's math add-on exposes float trig functions, including atan2.
		closeVec(ship.formationDest*vec3d_front(),i+1==subdivisions ? vec3d_up() : vec3d_front(-1),"orientation follows path until arrival",1e-6);
	}
	require(ship.applied.length==2,"one layout transition at each phase");
	require(ship.applied[0]==order.travel && ship.applied[1]==order.arrival,"separate moving and stationary layouts");
	closeVec(ship.position,vec3d(-100,0,0),"final position reached");
	closeVec(ship.rotation*vec3d_front(),vec3d_up(),"final ship facing is the FPV exit heading",1e-6);
}

void test_order_waits_for_movement_and_keeps_travel_layout() {
	PaintedFlightOrder@ order=orderFixture(); Ship ship;
	require(order.tick(ship,0.1)==OS_BLOCKING,"waiting for move");
	require(order.tick(ship,0.1)==OS_BLOCKING,"still waiting for move");
	require(order.step==1 && ship.applied.length==1,"no step or layout advance before movement completes");
	require(ship.applied[0]==order.travel,"travel layout remains active");
}

void test_order_valid_saved_state() {
	PaintedFlightOrder@ original=orderFixture();
	original.step=3; original.moveId=8; original.started=true;
	SaveFile file; original.save(file);
	PaintedFlightOrder loaded(file);
	require(loaded.step==3 && loaded.moveId==8 && loaded.started,"saved progress restored");
	require(loaded.travel==original.travel && loaded.arrival==original.arrival,"saved phase layouts restored");
	require(loaded.road.encode()==original.road.encode(),"saved path restored");
	closeVec(loaded.exitFacing*vec3d_front(),vec3d_up(),"saved arrival heading restored",1e-6);
}

void test_order_invalid_saved_state_completes_without_moving() {
	for(uint i=0;i<7;++i) {
		PaintedFlightOrder@ original=orderFixture();
		SaveFile file; original.save(file);
		if(i==0) file.uints[0]=0;
		if(i==1) file.uints[0]=subdivisions+1;
		if(i==2) file.strings[0]="[[1,2,3]]";
		if(i==3) file.strings[1]="broken";
		if(i==4) file.strings[2]="broken";
		if(i==5) { file.rotations[0].xyz=vec3d(); file.rotations[0].w=0; }
		if(i==6) { file.rotations[0].xyz=vec3d(1e7,0,0); file.rotations[0].w=1e7; }
		PaintedFlightOrder loaded(file); Ship ship; ship.position=vec3d(8,9,10);
		closeVec(loaded.getMoveDestination(ship),ship.position,"invalid saved destination fallback "+i);
		require(loaded.tick(ship,0.1)==OS_COMPLETED,"invalid saved order completes "+i);
		require(ship.destinations.length==0 && ship.applied.length==0,"invalid saved order has no effects "+i);
	}
}

void test_order_null_route_and_invalid_live_step() {
	PaintedFlightOrder noRoute(null,"","",vec3d_front()); Ship ship;
	closeVec(noRoute.getMoveDestination(ship),ship.position,"null route destination");
	require(noRoute.tick(ship,0.1)==OS_COMPLETED,"null route completes safely");
	PaintedFlightOrder@ order=orderFixture(); order.step=0;
	require(order.tick(ship,0.1)==OS_COMPLETED,"live zero step guard");
	order.step=999;
	require(order.tick(ship,0.1)==OS_COMPLETED,"live overflow step guard");
	require(ship.destinations.length==0,"bad route cannot emit move command");
}
