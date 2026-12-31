#pragma once
#include <cmath>
#include <string>
#include <deque>
#include <vector>

struct Vec {
    double x = 0, y = 0;
    Vec operator+(Vec v) const { return {x + v.x, y + v.y}; }
    Vec operator-(Vec v) const { return {x - v.x, y - v.y}; }
    Vec operator*(double k) const { return {x * k, y * k}; }
    double length() const { return std::hypot(x, y); }
};

struct Body {
    Vec position, velocity;
    double mass;
    unsigned color;
    bool star = false;
    std::deque<Vec> trail{};
    bool hole = false;
    int uid = 0;
    std::string name{};
    double radius() const {
        if (hole) return 3.6 * std::cbrt(mass);
        return star ? 4.5 * std::cbrt(mass) : 3 + 4 * std::cbrt(mass);
    }
};

struct Impact {
    Vec position;
    double radius;
    bool capture;
    int absorbed, survivor;
};

class World {
    int nextId = 1;
    std::vector<Vec> accelerations() const;
    void mergeContacts();
public:
    static constexpr double G = 6000;
    static constexpr double dt = 1.0 / 120;
    std::vector<Body> bodies;
    std::vector<Impact> impacts;
    int add(Body body, std::string name = {});
    Body* find(int uid);
    int steps = 0, collisions = 0;
    void step(bool record = true);
    void reset(int scene);
    void prepareScene(int scene);
    Vec momentum() const;
};
