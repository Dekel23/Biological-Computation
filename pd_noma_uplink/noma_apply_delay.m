function y = noma_apply_delay(x, delay, N)
%NOMA_APPLY_DELAY  Delay a column by an integer number of samples, zero-padded to length N.
%
%   y = NOMA_APPLY_DELAY(x, delay, N), with delay + numel(x) <= N.

if delay + numel(x) > N
    error('noma:delay', 'delay + numel(x) = %d exceeds the output length %d.', delay + numel(x), N);
end
y = zeros(N, 1);
y(delay + (1:numel(x))) = x(:);
end
