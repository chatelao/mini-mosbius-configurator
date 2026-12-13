v {xschem version=3.4.8RC file_version=1.2}
G {}
K {}
V {}
S {}
F {}
E {}
N -10 90 70 90 {
lab=b}
N 70 20 70 90 {
lab=b}
N -20 -10 30 -10 {lab=ibias}
N -20 -130 70 -130 {lab=out}
N 70 -130 70 -40 {lab=out}
C {sg13cmos5l_pr/sg13_hv_nmos.sym} 50 -10 0 0 {name=M2
l=1u
w="10u*ratio"
ng="2*ratio"
m=1
mm_ok=1
model=sg13_hv_nmos
spiceprefix=X
}
C {devices/lab_pin.sym} 70 -10 0 0 {name=pb lab=b}
C {devices/lab_pin.sym} -20 -10 2 1 {name=p1 lab=ibias}
C {devices/lab_pin.sym} -10 90 2 1 {name=p2 lab=b}
C {devices/iopin.sym} -20 -130 0 1 {name=p3 lab=out}
C {mosbius_implicit_port.sym} 10 -10 1 0 {name=e1}
C {mosbius_implicit_port.sym} 10 90 1 0 {name=e2}
