#include <cstdio>
#include <vector>
#include <string>

static int foo(int x) {
    return 100 / x;  // x=0 时便于制造一个崩溃
}

int main(int argc, char** argv) {
    int x = (argc > 1) ? std::stoi(argv[1]) : 0;
    std::printf("x=%d\n", x);
    return foo(x);
}
