#include <stdlib.h>
#include <unistd.h>
#include <sys/wait.h>
int main(){return system("true")+fork()*0+getpid()*0;}
