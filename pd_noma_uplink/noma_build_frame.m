function frameSym = noma_build_frame(dataSym, k, params)
%NOMA_BUILD_FRAME  Assemble user k's symbol frame: TDM pilot slot, guards, data.
%
%   frameSym = NOMA_BUILD_FRAME(dataSym, k, params) returns an Nf x 1 column
%   with user k's pilots in its own pilot slot, zeros in the other users'
%   slots and guards, and dataSym in the data field. The transmitter uses
%   it with the true data, the SIC stage with the detected data.

fr = params.derived.frame;
frameSym = complex(zeros(fr.Nf, 1));
if fr.Np > 0
    frameSym(fr.pilotIdx{k}) = params.derived.pilots(:, k);
end
frameSym(fr.dataIdx) = dataSym(:);
end
