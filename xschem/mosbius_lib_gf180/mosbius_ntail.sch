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
C {symbols/nfet_05v0.sym} 40 0 0 0 {name=M2
L=1.2u
W="30u*(tail/2)"
nf="4*(tail/2)"
m=1
ad="'int((nf+1)/2) * W/nf * 0.18u'"
pd="'2*int((nf+1)/2) * (W/nf + 0.18u)'"
as="'int((nf+2)/2) * W/nf * 0.18u'"
ps="'2*int((nf+2)/2) * (W/nf + 0.18u)'"
nrd="'0.18u / W'" nrs="'0.18u / W'"
sa=0 sb=0 sd=0
model=nfet_05v0
spiceprefix=X
}
C {devices/lab_pin.sym} 60 0 0 0 {name=pb lab=s}
C {devices/lab_pin.sym} -30 0 2 1 {name=p1 lab=g}
C {devices/lab_pin.sym} 60 100 2 1 {name=p2 lab=s}
C {devices/iopin.sym} 60 -120 0 1 {name=p3 lab=d}
C {mosbius_implicit_port.sym} -30 0 1 0 {name=e1}
C {mosbius_implicit_port.sym} 60 100 0 0 {name=e2}
