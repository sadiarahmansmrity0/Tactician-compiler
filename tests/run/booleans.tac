// && and || short-circuit: the right side would divide by zero.
int zero;
bool ok;
zero = 0;
ok = zero != 0 && 10 / zero > 1;
print ok;
ok = zero == 0 || 10 / zero > 1;
print ok;
print !ok;
print 1 < 2.5;
print 3.0 == 3;
print true != false;
