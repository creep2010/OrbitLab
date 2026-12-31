#include "physics.hpp"

int World::add(Body body, std::string name) {
    body.uid = nextId++;
    if (name.empty()) {
        name = body.hole ? "Бездна" : body.star ? "Звезда" : body.mass < 1 ? "Астероид" : "Планета";
        name += " " + std::to_string(body.uid);
    }
    body.name = name;
    bodies.push_back(body);
    return body.uid;
}

Body* World::find(int uid) {
    for (auto& b : bodies) if (b.uid == uid) return &b;
    return nullptr;
}

Vec World::momentum() const {
    Vec sum;
    for (const auto& b : bodies) sum = sum + b.velocity * b.mass;
    return sum;
}

std::vector<Vec> World::accelerations() const {
    std::vector<Vec> a(bodies.size());
    for (size_t i = 0; i < bodies.size(); ++i) {
        for (size_t j = i + 1; j < bodies.size(); ++j) {
            Vec d = bodies[j].position - bodies[i].position;
            double r = d.length();
            if (r == 0) continue;
            // Направление d/r умножаем на G/r² и массу второго тела.
            Vec field = d * (G / (r * r * r));
            a[i] = a[i] + field * bodies[j].mass;
            a[j] = a[j] - field * bodies[i].mass;
        }
    }
    return a;
}

void World::mergeContacts() {
    for (size_t i = 0; i < bodies.size(); ++i) {
        for (size_t j = i + 1; j < bodies.size(); ++j) {
            Body& a = bodies[i];
            const Body& b = bodies[j];
            if ((b.position - a.position).length() > a.radius() + b.radius()) continue;
            double total = a.mass + b.mass;
            a.position = (a.position * a.mass + b.position * b.mass) * (1 / total);
            a.velocity = (a.velocity * a.mass + b.velocity * b.mass) * (1 / total);
            // При захвате сохраняем имя и тип чёрной дыры.
            bool keepB = a.hole != b.hole ? b.hole : b.mass > a.mass;
            impacts.push_back({a.position, a.radius()+b.radius(), a.hole || b.hole,
                               keepB ? a.uid : b.uid, keepB ? b.uid : a.uid});
            if (keepB) {
                a.uid = b.uid;
                a.name = b.name;
                a.color = b.color;
                a.trail = b.trail;
            }
            a.hole = a.hole || b.hole;
            a.star = !a.hole && (a.star || b.star);
            a.mass = total;
            bodies.erase(bodies.begin() + j);
            ++collisions;
            // После слияния радиус изменился. Проверяем соседей заново.
            return mergeContacts();
        }
    }
}

void World::step(bool record) {
    impacts.clear();
    mergeContacts();
    // Leapfrog: половина шага скорости, полный шаг координат, вторая половина.
    auto a = accelerations();
    for (size_t i = 0; i < bodies.size(); ++i) {
        auto& b = bodies[i];
        b.velocity = b.velocity + a[i] * (dt / 2);
        b.position = b.position + b.velocity * dt;
    }
    mergeContacts();
    a = accelerations();
    ++steps;
    for (size_t i = 0; i < bodies.size(); ++i) {
        auto& b = bodies[i];
        b.velocity = b.velocity + a[i] * (dt / 2);
        if (record && steps % 4 == 0) {
            b.trail.push_back(b.position);
            if (b.trail.size() > 560) b.trail.pop_front();
        }
    }
}

void World::reset(int scene) {
    *this = World{};
    if (scene == 2) return;
    if (scene == 1) {
        double v = std::sqrt(G * 160 / (4 * 112));
        add({{-112,0},{0,-v},160,0xffad59,true},"Альфа");
        add({{112,0},{0,v},160,0x80ceff,true},"Бета");
        add({{0,315},{-78,0},2,0xec99cf},"Лира");
        return;
    }
    if (scene == 3) {
        Body hole{{0,0},{0,0},520,0xff9556};
        hole.hole = true;
        add(hole,"Горизонт");
        for (int i=0; i<5; ++i) {
            double r = 116 + 48*i, angle = i*2.4;
            Vec dir{std::cos(angle), std::sin(angle)};
            Vec tangent{-dir.y,dir.x};
            add({dir*r,tangent*std::sqrt(G*520/r),0.3,
                 i%2 ? 0x7ddbf5u : 0xffb673u});
        }
        add({{-300,95},{32,-4},1,0xff8677},"Икар");
        bodies.front().velocity = momentum() * (-1.0/520);
        return;
    }
    add({{0,0},{0,0},350,0xffb44e,true},"Гелиос");
    auto orbit = [&](double r, double angle, double mass, unsigned color, const char* name) {
        Vec dir{std::cos(angle), std::sin(angle)};
        Vec tangent{-dir.y, dir.x};
        add({dir*r, tangent*std::sqrt(G*350/r), mass, color}, name);
    };
    orbit(92, 0.6, 0.35, 0xff8767, "Пирра");
    orbit(157, 2.45, 0.4, 0x54d6ee, "Таласса");
    orbit(236, 5.55, 1.2, 0xf2bc89, "Эос");
    orbit(316, 3.6, 0.55, 0xa697ff, "Вега");
    bodies[0].velocity = momentum() * (-1.0/350);
}

void World::prepareScene(int n) {
    reset(n);
    // Прогрев строит реальные следы до первого кадра.
    for(int i=0;i< (n==0?1630:n==1?550:0);++i) step();
    if(n==3) {
        // Прокручиваем только орбитальные тела, чтобы Икар стартовал перед зрителем.
        Body visitor=bodies.back();
        bodies.pop_back();
        for(int i=0;i<1300;++i) step();
        bodies.push_back(visitor);
    }
    steps=0;
}
