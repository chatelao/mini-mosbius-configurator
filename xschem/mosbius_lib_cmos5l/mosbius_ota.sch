v {xschem version=3.4.8RC file_version=1.2}
G {}
K {}
V {}
S {}
F {}
E {}
N 100 -370 100 -110 {
lab=outp}
N 320 -370 320 -110 {
lab=outm}
N 100 -50 320 -50 {
lab=#net1}
N 320 -50 600 -50 {
lab=#net1}
N 600 -290 600 -50 {
lab=#net1}
N 550 -290 600 -290 {
lab=#net1}
N 100 -430 320 -430 {
lab=bp}
N 60 -400 60 -370 {
lab=outp}
N 60 -370 280 -370 {
lab=outp}
N 280 -400 280 -370 {
lab=outp}
N 190 -470 190 -430 {lab=bp}
N 530 -340 560 -340 {lab=ibias}
N 700 -200 700 -180 {
lab=well}
N 700 -120 700 -100 {
lab=itail}
N 800 -200 800 -180 {
lab=well}
N 800 -120 800 -80 {
lab=bn}
N 800 -80 830 -80 {lab=bn}
C {sg13cmos5l_pr/sg13_hv_nmos.sym} 80 -80 0 0 {name=M3
l=0.5u
w=40u
ng=8
m=1
mm_ok=1
model=sg13_hv_nmos
spiceprefix=X
}
C {devices/lab_pin.sym} 100 -80 0 0 {name=pb3 lab=bn}
C {sg13cmos5l_pr/sg13_hv_nmos.sym} 300 -80 0 0 {name=M4
l=0.5u
w=40u
ng=8
m=1
mm_ok=1
model=sg13_hv_nmos
spiceprefix=X
}
C {devices/lab_pin.sym} 320 -80 0 0 {name=pb4 lab=bn}
C {sg13cmos5l_pr/sg13_hv_pmos.sym} 80 -400 0 0 {name=M1
l=1u
w=60u
ng="60/pmos_width_per_finger"
m=1
mm_ok=1
model=sg13_hv_pmos
spiceprefix=X
}
C {devices/lab_pin.sym} 100 -400 0 0 {name=pb1 lab=bp}
C {sg13cmos5l_pr/sg13_hv_pmos.sym} 300 -400 0 0 {name=M2
l=1u
w=60u
ng="60/pmos_width_per_finger"
m=1
mm_ok=1
model=sg13_hv_pmos
spiceprefix=X
}
C {devices/lab_pin.sym} 320 -400 0 0 {name=pb2 lab=bp}
C {mosbius_nsink.sym} 550 -250 0 0 {name=Mtail ratio="tail" b=bn}
C {devices/lab_pin.sym} 400 -50 0 0 {name=ptail lab=itail}
C {devices/lab_pin.sym} 700 -200 2 1 {name=nwell1 lab=well}
C {devices/lab_pin.sym} 700 -100 2 1 {name=nwellsrc lab=itail}
C {devices/lab_pin.sym} 800 -200 2 1 {name=nwell2 lab=well}
C {devices/lab_pin.sym} 800 -80 2 1 {name=nwellrail lab=bn}
C {mosbius_implicit_port.sym} 830 -80 1 0 {name=e2}
C {devices/ipin.sym} 60 -80 2 1 {name=p1 lab=inp}
C {devices/ipin.sym} 280 -80 2 1 {name=p2 lab=inm}
C {devices/iopin.sym} 100 -200 0 1 {name=p3 lab=outp}
C {devices/iopin.sym} 320 -200 0 1 {name=p4 lab=outm}
C {devices/lab_pin.sym} 530 -340 2 1 {name=p5 lab=ibias}
C {devices/lab_pin.sym} 190 -470 0 1 {name=p7 lab=bp}
C {mosbius_implicit_port.sym} 560 -340 0 0 {name=e1}
T {well: the input pair shares one tub -- split to itail/rail by\nrwell_source/rwell_rail (Chip.bulk_follows_source)} 680 -270 0 0 0.2 0.2 {}
