v {xschem version=3.4.8RC file_version=1.2}
G {}
K {}
V {}
S {}
F {}
E {}
N 60 30 60 100 {
lab=s}
N 60 -120 60 -30 {
lab=d}
N -30 0 20 0 {lab=g}
C {sg13cmos5l_pr/sg13_hv_nmos.sym} 40 0 0 0 {name=M2
l=1u
w="20u*(tail/2)"
ng="4*(tail/2)"
m=1
mm_ok=1
model=sg13_hv_nmos
spiceprefix=X
}
C {devices/lab_pin.sym} 60 0 0 0 {name=pb lab=s}
C {devices/lab_pin.sym} -30 0 2 1 {name=p1 lab=g}
C {devices/lab_pin.sym} 60 100 2 1 {name=p2 lab=s}
C {devices/iopin.sym} 60 -120 0 1 {name=p3 lab=d}
C {mosbius_implicit_port.sym} -30 0 1 0 {name=e1}
C {mosbius_implicit_port.sym} 60 100 0 0 {name=e2}
