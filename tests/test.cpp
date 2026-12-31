#include "../src/physics.hpp"
#include <cassert>
#include <iostream>

int main() {
    World w;
    w.reset(2);
    w.step();
    assert(w.bodies.empty());
    w.bodies = {{{0,0},{4,0},2,0}, {{0,0},{-1,0},3,0}};
    w.step();
    assert(w.bodies.size()==1 && w.collisions==1);
    assert(w.bodies[0].mass==5 && w.bodies[0].velocity.x==1);
    w.reset(1);
    w.bodies.pop_back();
    for(int i=0;i<12000;++i) w.step();
    assert(std::abs(w.bodies[0].position.length()-112)<0.01);
    assert(w.bodies[0].trail.size()==560);
    w.reset(0);
    for(int i=0;i<7200;++i) w.step();
    assert(w.momentum().length()<1e-7 && w.bodies.size()==5);
    w.prepareScene(3);
    assert(w.bodies.size()==7 && w.steps==0);
    int holeId=w.bodies.front().uid;
    int target=w.bodies.back().uid;
    bool captured=false;
    for(int i=0;i<600;++i) {
        w.step();
        for(auto event:w.impacts)
            if(event.absorbed==target && event.survivor==holeId && event.capture) captured=true;
    }
    assert(w.find(holeId) && w.find(holeId)->mass>=521);
    assert(captured && w.find(holeId)->hole && !w.find(target));
    assert(w.momentum().length()<1e-7);
    w.reset(2);
    w.add({{0,0},{0,0},100,0,true});
    Body hole{{1,0},{2,0},10,0};
    hole.hole=true;
    int id=w.add(hole);
    w.step();
    assert(w.find(id)->hole && !w.find(id)->star && w.find(id)->mass==110);
    assert(w.impacts.size()==1 && w.impacts.front().survivor==id);
    w.step();
    assert(w.impacts.empty());
    std::cout << "OK: empty world, merger, orbit, trails, momentum, capture, identity\n";
}
