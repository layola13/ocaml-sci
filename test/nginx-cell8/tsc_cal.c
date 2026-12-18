#include <stdio.h>
#include <time.h>
#include <stdint.h>
static inline uint64_t rdtsc(void){unsigned lo,hi;__asm__ volatile("rdtsc":"=a"(lo),"=d"(hi));return ((uint64_t)hi<<32)|lo;}
int main(void){
  struct timespec ts={0,300000000};
  uint64_t a=rdtsc();
  nanosleep(&ts,0);
  uint64_t b=rdtsc();
  printf("%.0f\n",(b-a)/0.3);
  return 0;
}
