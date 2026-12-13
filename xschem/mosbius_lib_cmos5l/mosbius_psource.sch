v {xschem version=3.4.8RC file_version=1.2}
G {}
K {}
V {}
S {}
F {}
E {}
N 320 -160 320 -110 {
lab=b}
N 200 -160 320 -160 {
lab=b}
N 320 -50 320 -20 {
lab=out}
N 200 -80 280 -80 {lab=ibias}
C {sg13cmos5l_pr/sg13_hv_pmos.sym} 300 -80 0 0 {name=M2
l=1u
w="30u*ratio"
ng="30*ratio/pmos_width_per_finger"
m=1
mm_ok=1
model=sg13_hv_pmos
spiceprefix=X
}
C {devices/lab_pin.sym} 320 -80 0 0 {name=pb lab=b}
C {devices/lab_pin.sym} 200 -80 2 1 {name=p1 lab=ibias}
C {devices/lab_pin.sym} 200 -160 2 1 {name=p2 lab=b}
C {devices/iopin.sym} 320 -20 0 1 {name=p3 lab=out}
C {mosbius_implicit_port.sym} 240 -80 1 0 {name=e1}
C {mosbius_implicit_port.sym} 260 -160 1 0 {name=e2}
