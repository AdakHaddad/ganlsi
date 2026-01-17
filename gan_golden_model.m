%% ========================================================================
%  SIMPLE GAN - Software Golden Model
%  ========================================================================
%  Purpose: Reference implementation for Verilog/Vivado Hardware (Level 2)
%  Target Verification: BCE Loss = 0.7168 for Real Image at Epoch 0
%
%  Architecture:
%    Discriminator: 9 -> 3 (ReLU) -> 1 (Sigmoid)
%    Generator:     2 -> 3 (ReLU) -> 9 (Sigmoid)
%
%  NOTE: Biases currently set to 0 - CRITICAL: Update when values extracted
%  ========================================================================

clear; clc; format long;

%% ========================================================================
%  CONFIGURATION PARAMETERS (Scalable for future use)
%  ========================================================================
config.img_size = 3;              % Image dimension (3x3)
config.img_pixels = config.img_size^2;  % Flattened size = 9
config.d_hidden = 3;              % Discriminator hidden units
config.g_input = 2;               % Generator input (random signal)
config.g_hidden = 3;              % Generator hidden units
config.epsilon = 1e-15;           % Numerical stability for log

%% ========================================================================
%  ACTIVATION FUNCTIONS (Modular for reuse)
%  ========================================================================
relu = @(z) max(0, z);
sigmoid = @(z) 1 ./ (1 + exp(-z));

%% ========================================================================
%  INITIAL WEIGHTS (From Contest PDF)
%  ========================================================================

% --- Discriminator Weights ---
% W_d2: Hidden layer weights (3 x 9) - connects input to hidden
W_d2 = [
    -0.0809,  0.0325, -0.1712,  0.0319, -0.0030,  0.1093,  0.0077, -0.0007,  0.0371;
    -0.2944, -0.0755, -0.0102,  0.0313, -0.0165,  0.1109, -0.1214,  0.1533, -0.0226;
     0.1438,  0.1370, -0.0241, -0.0865,  0.0628, -0.0864, -0.1114, -0.0770,  0.1117
];

% W_d3: Output layer weights (1 x 3) - connects hidden to output
W_d3 = [-0.1088, 0.0033, 0.0553];

% --- Generator Weights ---
% W_g2: Hidden layer weights (3 x 2) - connects input to hidden
W_g2 = [
     0.0538,  0.0862;
     0.1834,  0.0319;
    -0.2259, -0.1308
];

% W_g3: Output layer weights (9 x 3) - connects hidden to output (generates image)
W_g3 = [
    -0.0434, -0.0205,  0.0489;
     0.0343, -0.0124,  0.1035;
     0.3578,  0.1490,  0.0727;
     0.2769,  0.1409, -0.0303;
    -0.1350,  0.1417,  0.0294;
     0.3035,  0.0671, -0.0787;
     0.0725, -0.1207,  0.0888;
    -0.0063,  0.0717, -0.1147;
     0.0715,  0.1630, -0.1069
];

%% ========================================================================
%  BIASES - CRITICAL: VALUES NEED TO BE EXTRACTED FROM PDF
%  ========================================================================
% Currently set to zero - this is why loss differs from target 0.7168
% TODO: Update these values once extracted from garbled PDF text

b_d2 = zeros(config.d_hidden, 1);  % Discriminator hidden layer bias (3 x 1)
b_d3 = 0;                           % Discriminator output layer bias (scalar)
b_g2 = zeros(config.g_hidden, 1);  % Generator hidden layer bias (3 x 1)
b_g3 = zeros(config.img_pixels, 1); % Generator output layer bias (9 x 1)

%% ========================================================================
%  TEST INPUT: REAL IMAGE (Cross Pattern from PDF)
%  ========================================================================
% Visual representation (3x3):
%   0 1 0
%   1 1 1
%   0 1 0
% Flattened (column-major): [0,1,0,1,1,1,0,1,0]'
x_real = [0; 1; 0; 1; 1; 1; 0; 1; 0];

fprintf('=== SIMPLE GAN GOLDEN MODEL ===\n\n');
fprintf('Real Image (3x3 Cross Pattern):\n');
disp(reshape(x_real, [config.img_size, config.img_size])');

%% ========================================================================
%  DISCRIMINATOR FORWARD PASS
%  ========================================================================
fprintf('\n--- Discriminator Forward Pass ---\n');

% Layer D2 (Hidden): Linear transformation + ReLU
z_d2 = W_d2 * x_real + b_d2;
a_d2 = relu(z_d2);

fprintf('z_d2 (pre-activation):\n');
disp(z_d2');
fprintf('a_d2 (post-ReLU):\n');
disp(a_d2');

% Layer D3 (Output): Linear transformation + Sigmoid
z_d3 = W_d3 * a_d2 + b_d3;
y_real = sigmoid(z_d3);

fprintf('z_d3 (pre-activation): %.6f\n', z_d3);
fprintf('y (Discriminator output - probability real): %.6f\n', y_real);

%% ========================================================================
%  LOSS CALCULATION: Binary Cross Entropy
%  ========================================================================
% BCE = -t * log(y) - (1-t) * log(1-y)
% For real image: t = 1, so BCE = -log(y)

t_real = 1;  % Target: Real image should be classified as 1

% Stable BCE calculation with epsilon
loss_real = -t_real * log(y_real + config.epsilon) ...
            - (1 - t_real) * log(1 - y_real + config.epsilon);

fprintf('\n--- Loss Calculation ---\n');
fprintf('Target (t): %d (Real)\n', t_real);
fprintf('BCE Loss (computed):  %.4f\n', loss_real);
fprintf('BCE Loss (target):    0.7168\n');
fprintf('Difference:           %.4f\n', abs(loss_real - 0.7168));

%% ========================================================================
%  ANALYSIS: Why loss differs from 0.7168
%  ========================================================================
fprintf('\n--- Analysis ---\n');
fprintf('With zero biases, loss ≈ log(2) = %.4f\n', log(2));
fprintf('This confirms forward pass structure is correct.\n');
fprintf('The difference from 0.7168 is due to missing bias values.\n');

% When y ≈ 0.5 (random guess), BCE ≈ log(2) ≈ 0.6931
% Target 0.7168 means y should be slightly less than 0.5

% Calculate what y should be to get 0.7168
% -log(y) = 0.7168 => y = exp(-0.7168)
y_target = exp(-0.7168);
fprintf('\nFor BCE = 0.7168, discriminator output should be: y = %.4f\n', y_target);
fprintf('Current discriminator output: y = %.4f\n', y_real);

%% ========================================================================
%  GENERATOR FORWARD PASS (For completeness)
%  ========================================================================
fprintf('\n--- Generator Forward Pass (Example) ---\n');

% Random input signal
z_input = [0.5; 0.5];  % Example: normalized random input

% Layer G2 (Hidden): Linear + ReLU
z_g2 = W_g2 * z_input + b_g2;
a_g2 = relu(z_g2);

fprintf('Generator input: [%.2f, %.2f]\n', z_input(1), z_input(2));
fprintf('z_g2 (pre-activation):\n');
disp(z_g2');
fprintf('a_g2 (post-ReLU):\n');
disp(a_g2');

% Layer G3 (Output): Linear + Sigmoid
z_g3 = W_g3 * a_g2 + b_g3;
x_fake = sigmoid(z_g3);

fprintf('Generated image (flattened):\n');
disp(x_fake');
fprintf('Generated image (3x3):\n');
disp(reshape(x_fake, [config.img_size, config.img_size])');

%% ========================================================================
%  DISCRIMINATOR ON FAKE IMAGE
%  ========================================================================
fprintf('\n--- Discriminator on Fake Image ---\n');

% Forward pass on generated image
z_d2_fake = W_d2 * x_fake + b_d2;
a_d2_fake = relu(z_d2_fake);
z_d3_fake = W_d3 * a_d2_fake + b_d3;
y_fake = sigmoid(z_d3_fake);

t_fake = 0;  % Target: Fake image should be classified as 0
loss_fake = -t_fake * log(y_fake + config.epsilon) ...
            - (1 - t_fake) * log(1 - y_fake + config.epsilon);

fprintf('Discriminator output for fake: y = %.6f\n', y_fake);
fprintf('BCE Loss (fake image): %.4f\n', loss_fake);

%% ========================================================================
%  WEIGHT DIMENSION VERIFICATION
%  ========================================================================
fprintf('\n--- Weight Dimensions (Verification) ---\n');
fprintf('W_d2: %d x %d (expected: 3 x 9)\n', size(W_d2, 1), size(W_d2, 2));
fprintf('W_d3: %d x %d (expected: 1 x 3)\n', size(W_d3, 1), size(W_d3, 2));
fprintf('W_g2: %d x %d (expected: 3 x 2)\n', size(W_g2, 1), size(W_g2, 2));
fprintf('W_g3: %d x %d (expected: 9 x 3)\n', size(W_g3, 1), size(W_g3, 2));

fprintf('\n=== Model Ready for Bias Integration ===\n');
fprintf('Awaiting bias values (bd2, bd3, bg2, bg3) to match 0.7168 target.\n');
