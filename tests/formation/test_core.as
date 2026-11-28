void closeVec(const vec3d& actual, const vec3d& expected, const string& label, double tolerance = 1e-8) {
	require(actual.distanceToSQ(expected) <= tolerance*tolerance,
		label+" actual=("+actual.x+","+actual.y+","+actual.z+") expected=("+expected.x+","+expected.y+","+expected.z+")");
}

void test_paint_roundtrip_and_type_limits() {
	PaintLayout layout;
	require(layout.typeFor("escort",true) == 1, "first design type");
	require(layout.typeFor("escort",true) == 1, "existing design must be reused");
	require(layout.typeFor("",true) == 0, "empty design rejected");
	for(int i=1; i<PAINT_TYPES; ++i) layout.typeFor("support "+i,true);
	require(layout.typeFor("overflow",true) == 0, "type cap");
	layout.bends[0] = -6; layout.bends[3] = 6;
	layout.cells[0] = 1; layout.cells[PAINT_CELLS-1] = PAINT_TYPES;
	PaintLayout loaded;
	require(loaded.decode(layout.encode()), "decode complete layout");
	require(loaded.encode() == layout.encode(), "roundtrip preserves exact cells and type names");
}

void test_paint_malformed_encodings() {
	PaintLayout layout;
	layout.typeFor("escort",true); layout.cells[0] = 1;
	string data = layout.encode();
	PaintLayout loaded;
	require(!loaded.decode(""), "short layout rejected");
	require(!loaded.decode("P2"+data.substr(2)), "unknown format rejected");
	string bent=data; bent[2] = 78;
	require(!loaded.decode(bent), "out-of-range spine rejected");
	string missing=data.substr(0,6+PAINT_CELLS);
	require(!loaded.decode(missing), "cell with missing design rejected");
	require(!loaded.decode(data+"AGescort"), "duplicate type rejected");
	require(!loaded.decode(data+"AA"), "empty type rejected");
	require(!loaded.decode(data+"AZ"), "invalid type length rejected");
	require(!loaded.decode(data+"AB"), "truncated type rejected");
}

void test_paint_bridge_respects_explicit_cells() {
	PaintLayout layout;
	int escort=layout.typeFor("escort",true), carrier=layout.typeFor("carrier",true);
	int center=PAINT_HALF*PAINT_SIDE+PAINT_HALF;
	layout.cells[center]=escort;
	layout.cells[(PAINT_LAYERS-1)*PAINT_AREA+center]=escort;
	layout.cells[4*PAINT_AREA+center]=carrier;
	array<int> volume; layout.fill(volume);
	require(volume.length==PAINT_CELLS,"volume size");
	for(int k=0;k<PAINT_LAYERS;++k)
		require(volume[k*PAINT_AREA+center]==(k==4 ? carrier : escort),"bridges preserve manually painted other design");
	require(layout.cells[PAINT_AREA+center]==0,"interpolation must not overwrite painted source grid");
}

void test_paint_branches_bridge_both_directions() {
	PaintLayout layout;
	int id=layout.typeFor("escort",true);
	layout.cells[5*PAINT_SIDE+5]=id;
	layout.cells[4*PAINT_AREA+5*PAINT_SIDE+1]=id;
	layout.cells[4*PAINT_AREA+5*PAINT_SIDE+9]=id;
	array<int> volume; layout.fill(volume);
	require(volume[2*PAINT_AREA+5*PAINT_SIDE+3]==id,"left branch joins center");
	require(volume[2*PAINT_AREA+5*PAINT_SIDE+7]==id,"right branch joins center");
}

void test_paint_local_coordinates() {
	PaintLayout layout;
	closeVec(layout.point(0,0,0),vec3d_front(-0.72),"aft endpoint");
	closeVec(layout.point(0,0,8),vec3d_front(0.72),"fore endpoint");
	closeVec(layout.point(1,0,4)-layout.point(0,0,4),vec3d_right(PAINT_STEP),"right slice axis");
	closeVec(layout.point(0,1,4)-layout.point(0,0,4),vec3d_up(PAINT_STEP),"up slice axis");
	layout.bends[0]=6; layout.bends[1]=-6; layout.bends[2]=-6; layout.bends[3]=6;
	for(uint k=0;k<PAINT_LAYERS;++k) {
		vec3d center=layout.point(0,0,k);
		vec3d right=layout.point(1,0,k)-center, up=layout.point(0,1,k)-center;
		vec3d tangent=layout.tangent(double(k)/(PAINT_LAYERS-1));
		require(abs(right.dot(tangent))<1e-9 && abs(up.dot(tangent))<1e-9,"bent slices remain perpendicular");
		require(abs(right.length-PAINT_STEP)<1e-9 && abs(up.length-PAINT_STEP)<1e-9,"bending preserves grid spacing");
	}
}

void test_flight_endpoints_and_tangent_continuity() {
	FlightPath path;
	path.record(vec3d(1,2,3)); path.record(vec3d(9,6,2)); path.record(vec3d(12,12,8));
	closeVec(path.sample(0,0),path.points[0],"first endpoint");
	closeVec(path.sample(0,1),path.points[1],"segment joins sample");
	closeVec(path.sample(1,0),path.points[1],"next segment starts at sample");
	closeVec(path.sample(1,1),path.points[2],"last endpoint");
	closeVec(path.direction(0,1),path.direction(1,0),"direction continuous at junction");
}

void test_flight_record_capacity() {
	FlightPath path;
	for(uint i=0;i<1024;++i) path.record(vec3d(i,double(i%17),double(i%7)));
	require(path.points.length==MAX_FLIGHT_POINTS,"bounded recording");
	closeVec(path.points[0],vec3d(0,0,0),"decimation preserves initial endpoint");
	closeVec(path.points.last,vec3d(1023,3,1),"decimation preserves newest endpoint");
}

void test_flight_roundtrip() {
	FlightPath path;
	path.record(vec3d(-1000.25,0,2)); path.record(vec3d(3,999.125,-0.25)); path.record(vec3d(1e6,1,-1e6));
	FlightPath loaded;
	require(loaded.decode(path.encode()),"path JSON decode");
	require(loaded.points.length==path.points.length,"path sample count");
	for(uint i=0;i<path.points.length;++i) closeVec(loaded.points[i],path.points[i],"path JSON numeric fidelity");
}

void test_flight_rejects_invalid_wire_data() {
	array<string> bad={"", "null", "{}", "[]", "[[0,0,0]]", "[[0,0,0],[0,0,0]]",
		"[[0,0,0],[0.001,0,0]]", "[[0,0],[1,2,3]]", "[[0,0,0],[1,2,3,4]]",
		"[[0,0,0],[10000001,0,0]]", "[[0,0,0],[1e999,0,0]]", "[[0,0,0],[true,1,2]]"};
	for(uint i=0;i<bad.length;++i) { FlightPath path; require(!path.decode(bad[i]),"malformed path "+i); }
	FlightPath tooLong;
	for(uint i=0;i<MAX_FLIGHT_POINTS+1;++i) tooLong.points.insertLast(vec3d(i,0,0));
	FlightPath path; require(!path.decode(tooLong.encode()),"wire sample count cap");
}

void test_flight_rejection_preserves_live_path() {
	FlightPath path;
	path.record(vec3d(1,2,3)); path.record(vec3d(4,5,6));
	string before=path.encode();
	require(!path.decode("[[0,0,0],[1,2,3],[4,5]]"),"malformed tail rejected");
	require(path.encode()==before,"failed decode is transactional");
}

void test_flight_duplicate_samples() {
	FlightPath path;
	path.record(vec3d(0,0,0)); path.record(vec3d(0.001,0,0)); path.record(vec3d(1,0,0));
	require(path.points.length==2,"record filters samples the decoder cannot accept");
	FlightPath loaded; require(loaded.decode(path.encode()),"recorded path remains decodable");
}

void test_flight_decimation_does_not_join_duplicate_neighbors() {
	FlightPath path;
	path.record(vec3d(0,0,0)); path.record(vec3d(3,0,0)); path.record(vec3d(0,0,0));
	for(uint i=1;i<=125;++i) path.record(vec3d(3000*i,0,0));
	path.record(vec3d(400000,0,0));
	require(path.points.length<=MAX_FLIGHT_POINTS,"capacity after close loop");
	FlightPath loaded;
	require(loaded.decode(path.encode()),"decimation never creates duplicate adjacent positions");
}

void test_flight_oscillating_path_stays_decodable() {
	FlightPath path;
	for(uint i=0;i<513;++i) path.record(vec3d(i%2,0,0));
	require(path.points.length<=MAX_FLIGHT_POINTS,"oscillating path remains bounded");
	closeVec(path.points[0],vec3d(),"oscillating path first endpoint");
	closeVec(path.points.last,vec3d(),"oscillating path newest endpoint");
	FlightPath loaded;
	require(loaded.decode(path.encode()),"alternating path remains decodable after repeated compaction");
}

void test_flight_safe_sampling_boundaries() {
	FlightPath path;
	closeVec(path.sample(0,0.5),vec3d(),"empty sample has safe fallback");
	closeVec(path.direction(0,0.5),vec3d_front(),"empty direction has safe fallback");
	path.record(vec3d(4,5,6));
	closeVec(path.sample(0,0.5),path.points[0],"single point sample");
	path.record(vec3d(10,20,30));
	closeVec(path.sample(0,-1),path.points[0],"negative parameter clamped");
	closeVec(path.sample(0,2),path.points[1],"overshoot parameter clamped");
	closeVec(path.sample(999,0.5),path.points.last,"invalid segment has endpoint fallback");
}

void test_flight_world_bounds_use_double_precision() {
	FlightPath path; path.record(vec3d()); path.record(vec3d(1,0,0));
	string before=path.encode();
	require(!path.record(vec3d(10000000.25,0,0)),"record rejects fractional world-bound overflow");
	require(!path.record(vec3d(0,-10000000.25,0)),"record rejects negative fractional world-bound overflow");
	require(!path.record(vec3d(sqrt(-1.0),0,0)),"record rejects NaN");
	require(!path.decode("[[0,0,0],[10000000.25,0,0]]"),"decode rejects fractional world-bound overflow");
	require(!path.decode("[[0,0,0],[0,-10000000.25,0]]"),"decode rejects negative fractional world-bound overflow");
	require(path.encode()==before,"bad coordinates leave live route unchanged");
	require(path.record(vec3d(1e7,-1e7,1e7)),"exact world boundary accepted");
}

void test_facing_all_axes_and_poles() {
	array<vec3d> directions={vec3d(1,0,0),vec3d(-1,0,0),vec3d(0,1,0),vec3d(0,-1,0),
		vec3d(0,0,1),vec3d(0,0,-1),vec3d(-1,1e-9,1e-9),vec3d(1e-7,1,-1e-7),
		vec3d(1e-7,-1,1e-7),vec3d(3,4,-5)};
	for(uint i=0;i<directions.length;++i) {
		quaterniond q=flightFacing(directions[i]);
		closeVec(q*vec3d_front(),directions[i].normalized(),"flight heading "+i,1e-6);
		require(abs(q.xyz.lengthSQ+q.w*q.w-1.0)<1e-8,"unit rotation "+i);
	}
}
