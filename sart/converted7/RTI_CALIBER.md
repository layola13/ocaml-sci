muse同步：std先一次性预编译，日常build传七个std crate的.rti根，不要传源码根（每编重编约20万行std），小程1.786s→0.022s。sart编译按此走。
