double sa_c_f64_dot(const double *a, const double *b,
                    long n, long reps) {
  double s = 0.0;
  for (long r = 0; r < reps; r++)
    for (long i = 0; i < n; i++)
      s += a[i] * b[i];
  return s;
}
/* Same signature as the rattle-float kernel, so one SA
   source links under either offload. */
double sa_rattle_f64_dot(const double *a, const double *b,
                         long n, long reps) {
  return sa_c_f64_dot(a, b, n, reps);
}
